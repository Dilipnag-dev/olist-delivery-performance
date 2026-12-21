/* 04 - Views that Power BI reads. Analysis window: Jan 2017 to Aug 2018
   (2016 has only 267 delivered orders in broken months). */
USE OlistDelivery;
GO
CREATE OR ALTER VIEW rpt.dim_date AS
SELECT full_date, year_no, quarter_no, month_no, month_name, month_start, weekday_name
FROM dw.dim_date
WHERE full_date BETWEEN '2017-01-01' AND '2018-12-31';
GO
CREATE OR ALTER VIEW rpt.dim_customer AS
SELECT customer_key, customer_unique_id, city, state, state_name, region FROM dw.dim_customer;
GO
CREATE OR ALTER VIEW rpt.dim_seller AS
SELECT seller_key, seller_code, city, state, state_name, region FROM dw.dim_seller;
GO
CREATE OR ALTER VIEW rpt.dim_product AS
SELECT product_key, category FROM dw.dim_product;
GO
CREATE OR ALTER VIEW rpt.fact_delivery AS
SELECT f.order_id, f.order_date, f.customer_key, f.seller_key, f.product_key,
       f.product_value, f.freight_value, f.distance_km, f.total_days, f.promised_days,
       f.approval_days, f.seller_days, f.transit_days, f.delay_days, f.is_late,
       f.delay_cause, f.review_score,
       CASE WHEN f.is_late = 1 THEN 'Late' ELSE 'On time' END AS delivery_result,
       CONCAT(s.state, ' > ', c.state) AS route,
       CASE WHEN f.delay_days <= -8 THEN '8+ days early'
            WHEN f.delay_days <  0  THEN '1-7 days early'
            WHEN f.delay_days =  0  THEN 'On the day'
            WHEN f.delay_days <= 3  THEN '1-3 days late'
            WHEN f.delay_days <= 7  THEN '4-7 days late'
            WHEN f.delay_days <= 14 THEN '8-14 days late'
            ELSE '15+ days late' END AS delay_bucket,
       CASE WHEN f.delay_days <= -8 THEN 1 WHEN f.delay_days < 0 THEN 2 WHEN f.delay_days = 0 THEN 3
            WHEN f.delay_days <= 3 THEN 4 WHEN f.delay_days <= 7 THEN 5 WHEN f.delay_days <= 14 THEN 6
            ELSE 7 END AS delay_bucket_order
FROM dw.fact_delivery f
JOIN dw.dim_customer c ON c.customer_key = f.customer_key
JOIN dw.dim_seller s   ON s.seller_key = f.seller_key
WHERE f.order_date BETWEEN '2017-01-01' AND '2018-08-31';
GO
