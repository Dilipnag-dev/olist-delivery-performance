/* 03 - Procedure that rebuilds the star schema from staging.
   Python calls it for you. All-or-nothing: an error rolls everything back. */
USE OlistDelivery;
GO
CREATE OR ALTER PROCEDURE etl.usp_load_warehouse
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        BEGIN TRANSACTION;

        DELETE FROM dw.fact_order_item;
        DELETE FROM dw.fact_delivery;
        DELETE FROM dw.dim_customer;
        DELETE FROM dw.dim_seller;
        DELETE FROM dw.dim_product;
        DELETE FROM dw.dim_date;

        /* ---- date: every day of 2016 to 2018 ---- */
        WITH digits AS (
            SELECT d FROM (VALUES (0),(1),(2),(3),(4),(5),(6),(7),(8),(9)) AS v(d)
        ), days AS (
            SELECT DATEADD(DAY, a.d + 10 * b.d + 100 * c.d + 1000 * e.d, CAST('2016-01-01' AS DATE)) AS full_date
            FROM digits a CROSS JOIN digits b CROSS JOIN digits c CROSS JOIN digits e
        )
        INSERT INTO dw.dim_date (full_date, year_no, quarter_no, month_no, month_name, month_start, weekday_name)
        SELECT full_date, YEAR(full_date), DATEPART(QUARTER, full_date), MONTH(full_date),
               DATENAME(MONTH, full_date), DATEFROMPARTS(YEAR(full_date), MONTH(full_date), 1),
               DATENAME(WEEKDAY, full_date)
        FROM days
        WHERE full_date < '2019-01-01';

        /* ---- other dimensions ---- */
        INSERT INTO dw.dim_customer (customer_key, customer_id, customer_unique_id, city, state, state_name, region, lat, lng)
        SELECT ROW_NUMBER() OVER (ORDER BY customer_id), customer_id, customer_unique_id, city, state, state_name, region, lat, lng
        FROM stg.customers;

        INSERT INTO dw.dim_seller (seller_key, seller_id, seller_code, city, state, state_name, region, lat, lng)
        SELECT ROW_NUMBER() OVER (ORDER BY seller_id), seller_id, LEFT(seller_id, 8), city, state, state_name, region, lat, lng
        FROM stg.sellers;

        INSERT INTO dw.dim_product (product_key, product_id, category, weight_g)
        SELECT ROW_NUMBER() OVER (ORDER BY product_id), product_id, category, weight_g
        FROM stg.products;

        /* ---- fact: order lines ---- */
        INSERT INTO dw.fact_order_item (order_id, order_item_id, product_key, seller_key, order_date, price, freight_value)
        SELECT i.order_id, i.order_item_id, p.product_key, s.seller_key, CAST(o.purchased_at AS DATE), i.price, i.freight_value
        FROM stg.order_items i
        JOIN stg.orders o      ON o.order_id = i.order_id
        JOIN dw.dim_product p  ON p.product_id = i.product_id
        JOIN dw.dim_seller s   ON s.seller_id = i.seller_id;

        /* ---- fact: deliveries ---- */
        WITH order_totals AS (
            SELECT order_id, COUNT(*) AS item_count, COUNT(DISTINCT seller_id) AS seller_count,
                   SUM(price) AS product_value, SUM(freight_value) AS freight_value,
                   MAX(dispatch_deadline) AS dispatch_deadline
            FROM stg.order_items
            GROUP BY order_id
        ), main_item AS (   /* the most expensive item decides the order's seller and product */
            SELECT order_id, seller_key, product_key,
                   ROW_NUMBER() OVER (PARTITION BY order_id ORDER BY price DESC, order_item_id) AS rn
            FROM dw.fact_order_item
        ), timings AS (
            SELECT o.order_id, o.customer_id, CAST(o.purchased_at AS DATE) AS order_date,
                   DATEDIFF(SECOND, o.purchased_at, o.delivered_at) / 86400.0         AS total_days,
                   DATEDIFF(DAY, o.purchased_at, o.promised_date)                     AS promised_days,
                   DATEDIFF(SECOND, o.purchased_at, o.approved_at) / 86400.0          AS approval_days,
                   DATEDIFF(SECOND, o.approved_at, o.handed_to_carrier_at) / 86400.0  AS seller_days,
                   DATEDIFF(SECOND, o.handed_to_carrier_at, o.delivered_at) / 86400.0 AS transit_days,
                   /* late = delivered on a calendar day AFTER the promised day */
                   DATEDIFF(DAY, o.promised_date, o.delivered_at)                     AS delay_days,
                   DATEDIFF(DAY, t.dispatch_deadline, o.handed_to_carrier_at)         AS seller_overrun_days,
                   t.item_count, t.seller_count, t.product_value, t.freight_value
            FROM stg.orders o
            JOIN order_totals t ON t.order_id = o.order_id
            WHERE o.status = 'delivered' AND o.delivered_at IS NOT NULL
        ), flagged AS (
            SELECT *, CASE WHEN approval_days >= 0 AND seller_days >= 0 AND transit_days >= 0
                           THEN 1 ELSE 0 END AS has_valid_stages
            FROM timings
        )
        INSERT INTO dw.fact_delivery (order_id, order_date, customer_key, seller_key, product_key, item_count, seller_count,
               product_value, freight_value, distance_km, total_days, promised_days, approval_days, seller_days, transit_days,
               delay_days, is_late, seller_overrun_days, delay_cause, review_score)
        SELECT f.order_id, f.order_date, c.customer_key, m.seller_key, m.product_key, f.item_count, f.seller_count,
               f.product_value, f.freight_value,
               /* haversine: straight-line distance between seller and customer */
               2 * 6371 * ASIN(SQRT(POWER(SIN(RADIANS(c.lat - s.lat) / 2), 2)
                   + COS(RADIANS(s.lat)) * COS(RADIANS(c.lat)) * POWER(SIN(RADIANS(c.lng - s.lng) / 2), 2))),
               f.total_days, f.promised_days,
               CASE WHEN f.has_valid_stages = 1 THEN f.approval_days END,
               CASE WHEN f.has_valid_stages = 1 THEN f.seller_days END,
               CASE WHEN f.has_valid_stages = 1 THEN f.transit_days END,
               f.delay_days, CASE WHEN f.delay_days > 0 THEN 1 ELSE 0 END, f.seller_overrun_days,
               CASE WHEN f.delay_days <= 0                      THEN 'On time'
                    WHEN f.seller_overrun_days IS NULL          THEN 'Unknown'
                    WHEN f.seller_overrun_days <= 0             THEN 'Carrier'
                    WHEN f.seller_overrun_days >= f.delay_days  THEN 'Seller'
                    ELSE 'Both' END,
               r.review_score
        FROM flagged f
        JOIN main_item m       ON m.order_id = f.order_id AND m.rn = 1
        JOIN dw.dim_customer c ON c.customer_id = f.customer_id
        JOIN dw.dim_seller s   ON s.seller_key = m.seller_key
        LEFT JOIN stg.reviews r ON r.order_id = f.order_id;

        /* ---- log what was loaded ---- */
        DECLARE @batch INT = (SELECT COALESCE(MAX(batch_id), 0) + 1 FROM etl.load_log);
        INSERT INTO etl.load_log (batch_id, table_name, row_count)
        SELECT @batch, 'dw.dim_date', COUNT(*) FROM dw.dim_date        UNION ALL
        SELECT @batch, 'dw.dim_customer', COUNT(*) FROM dw.dim_customer UNION ALL
        SELECT @batch, 'dw.dim_seller', COUNT(*) FROM dw.dim_seller     UNION ALL
        SELECT @batch, 'dw.dim_product', COUNT(*) FROM dw.dim_product   UNION ALL
        SELECT @batch, 'dw.fact_order_item', COUNT(*) FROM dw.fact_order_item UNION ALL
        SELECT @batch, 'dw.fact_delivery', COUNT(*) FROM dw.fact_delivery;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW;
    END CATCH
END;
GO
