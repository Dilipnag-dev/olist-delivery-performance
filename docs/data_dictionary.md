# Data dictionary: `dw.fact_delivery`
One row per delivered order.

| Column | Meaning |
|---|---|
| order_date | Day of purchase |
| customer_key, seller_key, product_key | Links to the dimensions. Seller and product come from the most expensive item |
| item_count, seller_count | Number of items and different sellers in the order |
| product_value, freight_value | Money in Brazilian reais (R$) |
| distance_km | Straight line between seller and customer zip-code areas |
| total_days | Purchase to delivery |
| promised_days | Purchase to promised date |
| approval_days | Purchase to payment approval |
| seller_days | Approval to carrier handover |
| transit_days | Carrier handover to delivery |
| delay_days | Delivery day minus promised day. Negative = early |
| is_late | 1 if delay_days is above 0 |
| seller_overrun_days | Handover day minus the seller's dispatch deadline |
| delay_cause | On time, Carrier, Seller, Both or Unknown |
| review_score | 1 to 5, the most recent review. Blank if none |

**Delay cause rule:** seller met the deadline = Carrier. Seller's overrun covers the whole delay = Seller. Covers part of it = Both.
