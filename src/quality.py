"""Data-quality gate. The pipeline stops if any rule fails."""
import pandas as pd


def run_checks(clean: dict[str, pd.DataFrame], delivery: pd.DataFrame) -> pd.DataFrame:
    orders, items = clean["orders"], clean["order_items"]
    late = delivery["is_late"] == 1
    rules = [
        ("order_id is unique", orders["order_id"].duplicated().sum()),
        ("customer_id is unique", clean["customers"]["customer_id"].duplicated().sum()),
        ("seller_id is unique", clean["sellers"]["seller_id"].duplicated().sum()),
        ("one review per order", clean["reviews"]["order_id"].duplicated().sum()),
        ("every item belongs to an order", (~items["order_id"].isin(orders["order_id"])).sum()),
        ("every item has a known seller", (~items["seller_id"].isin(clean["sellers"]["seller_id"])).sum()),
        ("every item has a known product", (~items["product_id"].isin(clean["products"]["product_id"])).sum()),
        ("no negative price or freight", ((items["price"] < 0) | (items["freight_value"] < 0)).sum()),
        ("review score is 1 to 5", (~clean["reviews"]["review_score"].between(1, 5)).sum()),
        ("one row per order in delivery table", delivery["order_id"].duplicated().sum()),
        ("late orders always have a delay", (late & (delivery["delay_days"] <= 0)).sum()),
        ("on-time orders have no delay cause", (~late & (delivery["delay_cause"] != "On time")).sum()),
    ]
    # Coverage rule: more than 2% missing distances means the zip code join is broken
    missing = delivery["distance_km"].isna()
    rules.append(("distance known for 98%+ of orders", int(missing.sum()) if missing.mean() > 0.02 else 0))
    report = pd.DataFrame(rules, columns=["rule", "failed_rows"])
    report["result"] = report["failed_rows"].map(lambda n: "PASS" if n == 0 else "FAIL")
    return report
