/* 05 - Data-quality checks on the finished warehouse. Every row should say PASS. */
USE OlistDelivery;
GO
WITH checks AS (
    SELECT 1 AS check_no, 'Order lines loaded = order lines in staging' AS check_name,
           ABS((SELECT COUNT(*) FROM stg.order_items) - (SELECT COUNT(*) FROM dw.fact_order_item)) AS failed_rows
    UNION ALL
    SELECT 2, 'Deliveries loaded = delivered orders in staging',
           ABS((SELECT COUNT(*) FROM stg.orders WHERE status = 'delivered' AND delivered_at IS NOT NULL)
             - (SELECT COUNT(*) FROM dw.fact_delivery))
    UNION ALL
    SELECT 3, 'Order value matches the sum of its lines',
           (SELECT COUNT(*) FROM dw.fact_delivery f
            JOIN (SELECT order_id, SUM(price) AS total FROM dw.fact_order_item GROUP BY order_id) i
              ON i.order_id = f.order_id
            WHERE f.product_value <> i.total)
    UNION ALL
    SELECT 4, 'is_late agrees with delay_days',
           (SELECT COUNT(*) FROM dw.fact_delivery
            WHERE (is_late = 1 AND delay_days <= 0) OR (is_late = 0 AND delay_days > 0))
    UNION ALL
    SELECT 5, 'Only late orders have a delay cause',
           (SELECT COUNT(*) FROM dw.fact_delivery
            WHERE (is_late = 0 AND delay_cause <> 'On time') OR (is_late = 1 AND delay_cause = 'On time'))
    UNION ALL
    SELECT 6, 'The three stages add up to total days',
           (SELECT COUNT(*) FROM dw.fact_delivery
            WHERE ABS(approval_days + seller_days + transit_days - total_days) > 0.01)
    UNION ALL
    SELECT 7, 'Distance missing for under 2% of orders',
           (SELECT CASE WHEN AVG(CASE WHEN distance_km IS NULL THEN 1.0 ELSE 0.0 END) > 0.02 THEN 1 ELSE 0 END
            FROM dw.fact_delivery)
)
SELECT check_no, check_name, failed_rows, CASE WHEN failed_rows = 0 THEN 'PASS' ELSE 'FAIL' END AS result
FROM checks
ORDER BY check_no;
GO
