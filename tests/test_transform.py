"""Unit tests for the business rules. Run with:  pytest"""
import sys
from pathlib import Path

import pandas as pd
import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from transform import (build_delivery_table, classify_delay, clean_geolocation,  # noqa: E402
                       clean_reviews, haversine_km)


def test_delay_cause_rules():
    delay = pd.Series([0, 5, 5, 5, 5])
    overrun = pd.Series([3, -1, 5, 2, None])
    assert list(classify_delay(delay, overrun)) == ["On time", "Carrier", "Seller", "Both", "Unknown"]


def test_distance_sao_paulo_to_rio():
    assert haversine_km(-23.55, -46.63, -22.91, -43.17) == pytest.approx(361, abs=5)


def test_latest_review_wins():
    reviews = pd.DataFrame({
        "review_id": ["a", "b"], "order_id": ["o1", "o1"], "review_score": [5, 1],
        "review_answer_timestamp": ["2018-01-01 10:00:00", "2018-01-05 10:00:00"]})
    assert clean_reviews(reviews)["review_score"].tolist() == [1]


def test_gps_points_outside_brazil_are_dropped():
    geo = pd.DataFrame({"geolocation_zip_code_prefix": ["01001"] * 2,
                        "geolocation_lat": [-23.5, 45.0], "geolocation_lng": [-46.6, 9.0]})
    assert clean_geolocation(geo)["lat"].tolist() == [-23.5]


def _one_order(delivered: str) -> pd.DataFrame:
    ts = pd.to_datetime
    place = {"state": ["SP"], "region": ["Southeast"], "lat": [-23.5], "lng": [-46.6]}
    clean = {
        "orders": pd.DataFrame({
            "order_id": ["o"], "customer_id": ["c"], "status": ["delivered"],
            "purchased_at": ts(["2018-01-01 09:00"]), "approved_at": ts(["2018-01-01 10:00"]),
            "handed_to_carrier_at": ts(["2018-01-03 10:00"]), "delivered_at": ts([delivered]),
            "promised_date": ts(["2018-01-10"])}),
        "order_items": pd.DataFrame({
            "order_id": ["o", "o"], "order_item_id": [1, 2], "product_id": ["p1", "p2"],
            "seller_id": ["s1", "s2"], "price": [10.0, 90.0], "freight_value": [5.0, 5.0],
            "dispatch_deadline": ts(["2018-01-05", "2018-01-05"])}),
        "reviews": pd.DataFrame({"order_id": ["o"], "review_score": [4]}),
        "customers": pd.DataFrame({"customer_id": ["c"], "customer_unique_id": ["u"], **place}),
        "sellers": pd.DataFrame({"seller_id": ["s1", "s2"], **{k: v * 2 for k, v in place.items()}}),
        "products": pd.DataFrame({"product_id": ["p1", "p2"], "category": ["Toys", "Auto"]}),
    }
    return build_delivery_table(clean, "2017-01-01", "2018-08-31")


def test_delivery_on_the_promised_day_is_not_late():
    assert _one_order("2018-01-10 23:00").loc[0, "is_late"] == 0


def test_delivery_one_day_after_is_late_and_order_is_not_duplicated():
    result = _one_order("2018-01-11 08:00")
    assert len(result) == 1
    row = result.iloc[0]
    assert (row["is_late"], row["delay_days"], row["delay_cause"]) == (1, 1, "Carrier")
    assert (row["seller_id"], row["product_value"]) == ("s2", 100.0)
