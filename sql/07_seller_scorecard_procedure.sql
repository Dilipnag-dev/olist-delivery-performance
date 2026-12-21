/* 07 - Reusable seller scorecard.
   Example: EXEC rpt.usp_seller_scorecard @min_orders = 50, @seller_state = 'SP'; */
USE OlistDelivery;
GO
CREATE OR ALTER PROCEDURE rpt.usp_seller_scorecard
    @from_date DATE = '2017-01-01', @to_date DATE = '2018-08-31',
    @min_orders INT = 30, @seller_state CHAR(2) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT s.seller_code, s.state, COUNT(*) AS orders, SUM(f.is_late) AS late_orders,
           ROUND(100.0 * AVG(1.0 * f.is_late), 1) AS late_pct,
           SUM(CASE WHEN f.delay_cause IN ('Seller', 'Both') THEN 1 ELSE 0 END) AS seller_caused_late,
           ROUND(AVG(f.seller_days), 1) AS avg_dispatch_days,
           ROUND(AVG(1.0 * f.review_score), 2) AS avg_review, SUM(f.product_value) AS revenue
    FROM rpt.fact_delivery f
    JOIN rpt.dim_seller s ON s.seller_key = f.seller_key
    WHERE f.order_date BETWEEN @from_date AND @to_date
      AND (@seller_state IS NULL OR s.state = @seller_state)
    GROUP BY s.seller_code, s.state
    HAVING COUNT(*) >= @min_orders
    ORDER BY seller_caused_late DESC, late_pct DESC;
END;
GO
EXEC rpt.usp_seller_scorecard;
GO
