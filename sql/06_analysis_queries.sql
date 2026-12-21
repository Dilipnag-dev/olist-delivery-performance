/* 06 - Business questions answered in SQL.
   Run one block at a time: select it, then press F5. */
USE OlistDelivery;
GO
/* Q1. How are we performing overall? */
SELECT COUNT(*)                                    AS delivered_orders,
       SUM(is_late)                                AS late_orders,
       ROUND(100.0 * AVG(1.0 - is_late), 2)        AS on_time_pct,
       ROUND(AVG(total_days), 2)                   AS avg_delivery_days,
       ROUND(AVG(1.0 * promised_days), 2)          AS avg_promised_days,
       ROUND(AVG(1.0 * review_score), 2)           AS avg_review,
       SUM(CASE WHEN is_late = 1 THEN product_value ELSE 0 END) AS late_order_value
FROM rpt.fact_delivery;
GO
/* Q2. How does the late rate move month by month? (LAG + moving average) */
WITH monthly AS (
    SELECT d.month_start, COUNT(*) AS orders, 100.0 * AVG(1.0 * f.is_late) AS late_pct,
           AVG(f.transit_days) AS avg_transit_days
    FROM rpt.fact_delivery f
    JOIN rpt.dim_date d ON d.full_date = f.order_date
    GROUP BY d.month_start
)
SELECT month_start, orders, ROUND(late_pct, 2) AS late_pct,
       ROUND(late_pct - LAG(late_pct) OVER (ORDER BY month_start), 2) AS change_vs_last_month,
       ROUND(AVG(late_pct) OVER (ORDER BY month_start ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 2) AS moving_avg_3m,
       ROUND(avg_transit_days, 2) AS avg_transit_days
FROM monthly
ORDER BY month_start;
GO
/* Q3. Which stage takes the extra time when an order is late? */
SELECT CASE WHEN is_late = 1 THEN 'Late' ELSE 'On time' END AS delivery_result, COUNT(*) AS orders,
       ROUND(AVG(approval_days), 2) AS approval_days, ROUND(AVG(seller_days), 2) AS seller_days,
       ROUND(AVG(transit_days), 2)  AS transit_days
FROM rpt.fact_delivery
WHERE transit_days IS NOT NULL
GROUP BY CASE WHEN is_late = 1 THEN 'Late' ELSE 'On time' END
ORDER BY delivery_result;
GO
/* Q4. Who caused the late orders? */
SELECT delay_cause, COUNT(*) AS late_orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_late
FROM rpt.fact_delivery
WHERE is_late = 1
GROUP BY delay_cause
ORDER BY late_orders DESC;
GO
/* Q5. How late is too late? (review score by delay) */
SELECT delay_bucket, COUNT(*) AS orders, ROUND(AVG(1.0 * review_score), 2) AS avg_review,
       ROUND(100.0 * AVG(CASE WHEN review_score IS NULL THEN NULL WHEN review_score <= 2 THEN 1.0 ELSE 0.0 END), 1) AS bad_review_pct
FROM rpt.fact_delivery
GROUP BY delay_bucket, delay_bucket_order
ORDER BY delay_bucket_order;
GO
/* Q6. Which states have more late orders than they should?
       excess = late orders above what the national rate would give */
WITH overall AS (
    SELECT AVG(1.0 * is_late) AS late_rate FROM rpt.fact_delivery
), by_state AS (
    SELECT c.state, c.state_name, COUNT(*) AS orders, SUM(f.is_late) AS late_orders, AVG(1.0 * f.is_late) AS late_rate
    FROM rpt.fact_delivery f
    JOIN rpt.dim_customer c ON c.customer_key = f.customer_key
    GROUP BY c.state, c.state_name
)
SELECT b.state, b.state_name, b.orders, b.late_orders, ROUND(100 * b.late_rate, 1) AS late_pct,
       ROUND(b.late_orders - b.orders * n.late_rate, 0) AS excess_late_orders,
       RANK() OVER (ORDER BY b.late_orders - b.orders * n.late_rate DESC) AS priority
FROM by_state b CROSS JOIN overall n
ORDER BY priority;
GO
/* Q7. Are late orders concentrated in a few sellers? (Pareto with running total) */
WITH seller AS (
    SELECT s.seller_code, s.state, COUNT(*) AS orders, SUM(f.is_late) AS late_orders,
           SUM(CASE WHEN f.delay_cause IN ('Seller', 'Both') THEN 1 ELSE 0 END) AS seller_caused
    FROM rpt.fact_delivery f
    JOIN rpt.dim_seller s ON s.seller_key = f.seller_key
    GROUP BY s.seller_code, s.state
)
SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY late_orders DESC, seller_code) AS seller_rank,
       seller_code, state, orders, late_orders, ROUND(100.0 * late_orders / orders, 1) AS late_pct, seller_caused,
       ROUND(100.0 * SUM(late_orders) OVER (ORDER BY late_orders DESC, seller_code ROWS UNBOUNDED PRECEDING)
             / SUM(late_orders) OVER (), 1) AS running_pct_of_late
FROM seller
ORDER BY seller_rank;
GO
/* Q8. Which routes should the carrier fix first? (100+ orders) */
SELECT TOP (15) route, COUNT(*) AS orders, SUM(is_late) AS late_orders,
       ROUND(100.0 * AVG(1.0 * is_late), 1) AS late_pct, ROUND(AVG(transit_days), 1) AS avg_transit_days,
       ROUND(AVG(distance_km), 0) AS avg_distance_km
FROM rpt.fact_delivery
GROUP BY route
HAVING COUNT(*) >= 100
ORDER BY late_orders DESC, route;
GO
