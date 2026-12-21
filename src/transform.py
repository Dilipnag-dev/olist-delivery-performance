"""TRANSFORM: turn the raw files into clean tables ready for SQL Server."""
import numpy as np
import pandas as pd

STATES = {  # code: (name, region)
    "AC": ("Acre", "North"), "AL": ("Alagoas", "Northeast"), "AP": ("Amapa", "North"),
    "AM": ("Amazonas", "North"), "BA": ("Bahia", "Northeast"), "CE": ("Ceara", "Northeast"),
    "DF": ("Distrito Federal", "Central-West"), "ES": ("Espirito Santo", "Southeast"),
    "GO": ("Goias", "Central-West"), "MA": ("Maranhao", "Northeast"),
    "MT": ("Mato Grosso", "Central-West"), "MS": ("Mato Grosso do Sul", "Central-West"),
    "MG": ("Minas Gerais", "Southeast"), "PA": ("Para", "North"), "PB": ("Paraiba", "Northeast"),
    "PR": ("Parana", "South"), "PE": ("Pernambuco", "Northeast"), "PI": ("Piaui", "Northeast"),
    "RJ": ("Rio de Janeiro", "Southeast"), "RN": ("Rio Grande do Norte", "Northeast"),
    "RS": ("Rio Grande do Sul", "South"), "RO": ("Rondonia", "North"), "RR": ("Roraima", "North"),
    "SC": ("Santa Catarina", "South"), "SP": ("Sao Paulo", "Southeast"),
    "SE": ("Sergipe", "Northeast"), "TO": ("Tocantins", "North"),
}
# Two categories have no row in Olist's translation file
EXTRA_TRANSLATIONS = {
    "pc_gamer": "pc_gamer",
    "portateis_cozinha_e_preparadores_de_alimentos": "portable_kitchen_food_preparers",
}


def clean_geolocation(geo: pd.DataFrame) -> pd.DataFrame:
    """1 million GPS points -> one median point per zip prefix.

    Points outside Brazil are typing errors, so they are dropped first.
    The median is used because it ignores the remaining outliers.
    """
    geo = geo.drop_duplicates()
    inside = geo["geolocation_lat"].between(-34, 6) & geo["geolocation_lng"].between(-74, -34)
    return (geo[inside]
            .groupby("geolocation_zip_code_prefix", as_index=False)
            .agg(lat=("geolocation_lat", "median"), lng=("geolocation_lng", "median"))
            .rename(columns={"geolocation_zip_code_prefix": "zip_prefix"}))


def _add_place(df: pd.DataFrame, prefix: str, zips: pd.DataFrame) -> pd.DataFrame:
    df = df.rename(columns={f"{prefix}_zip_code_prefix": "zip_prefix",
                            f"{prefix}_city": "city", f"{prefix}_state": "state"})
    df["city"] = df["city"].str.strip().str.title()
    df["state_name"] = df["state"].map(lambda s: STATES[s][0])
    df["region"] = df["state"].map(lambda s: STATES[s][1])
    return df.merge(zips, on="zip_prefix", how="left", validate="many_to_one")


def clean_orders(orders: pd.DataFrame) -> pd.DataFrame:
    orders = orders.rename(columns={
        "order_status": "status", "order_purchase_timestamp": "purchased_at",
        "order_approved_at": "approved_at", "order_delivered_carrier_date": "handed_to_carrier_at",
        "order_delivered_customer_date": "delivered_at",
        "order_estimated_delivery_date": "promised_date"})
    for col in ["purchased_at", "approved_at", "handed_to_carrier_at", "delivered_at", "promised_date"]:
        orders[col] = pd.to_datetime(orders[col], format="%Y-%m-%d %H:%M:%S")
    return orders


def clean_products(products: pd.DataFrame, translation: pd.DataFrame) -> pd.DataFrame:
    names = dict(zip(translation.iloc[:, 0], translation.iloc[:, 1])) | EXTRA_TRANSLATIONS
    category = products["product_category_name"].map(names).fillna("unknown")
    return pd.DataFrame({
        "product_id": products["product_id"],
        "category": category.str.replace("_", " ").str.capitalize(),
        "weight_g": products["product_weight_g"],
    })


def clean_reviews(reviews: pd.DataFrame) -> pd.DataFrame:
    """Some orders have more than one review: keep the most recent answer."""
    reviews = reviews.assign(answered_at=pd.to_datetime(reviews["review_answer_timestamp"]))
    return (reviews.sort_values(["answered_at", "review_id"])
            .drop_duplicates("order_id", keep="last")
            [["order_id", "review_score", "answered_at"]].reset_index(drop=True))


def transform_all(raw: dict[str, pd.DataFrame]) -> dict[str, pd.DataFrame]:
    zips = clean_geolocation(raw["geolocation"])
    items = raw["order_items"].rename(columns={"shipping_limit_date": "dispatch_deadline"})
    items["dispatch_deadline"] = pd.to_datetime(items["dispatch_deadline"])
    return {
        "customers": _add_place(raw["customers"], "customer", zips),
        "sellers": _add_place(raw["sellers"], "seller", zips),
        "products": clean_products(raw["products"], raw["product_category_name_translation"]),
        "orders": clean_orders(raw["orders"]),
        "order_items": items,
        "reviews": clean_reviews(raw["order_reviews"]),
    }


# ---------------------------------------------------------------- order-level metrics
def haversine_km(lat1, lng1, lat2, lng2):
    """Straight-line distance between two GPS points."""
    lat1, lng1, lat2, lng2 = map(np.radians, (lat1, lng1, lat2, lng2))
    a = np.sin((lat2 - lat1) / 2) ** 2 + np.cos(lat1) * np.cos(lat2) * np.sin((lng2 - lng1) / 2) ** 2
    return 2 * 6371 * np.arcsin(np.sqrt(a))


def classify_delay(delay_days, overrun_days):
    """Who caused a late delivery?

    overrun = days the seller missed their own dispatch deadline.
      seller met the deadline            -> Carrier
      overrun explains the whole delay   -> Seller
      overrun explains part of the delay -> Both
    """
    return np.select(
        [delay_days <= 0, overrun_days.isna(), overrun_days <= 0, overrun_days >= delay_days],
        ["On time", "Unknown", "Carrier", "Seller"], default="Both")


def build_delivery_table(clean: dict[str, pd.DataFrame], start: str, end: str) -> pd.DataFrame:
    """One row per delivered order in the window. Same rules as the SQL warehouse."""
    items = clean["order_items"]
    totals = items.groupby("order_id").agg(
        item_count=("order_item_id", "size"), seller_count=("seller_id", "nunique"),
        product_value=("price", "sum"), freight_value=("freight_value", "sum"),
        dispatch_deadline=("dispatch_deadline", "max"))
    # main seller/product = the most expensive item in the order
    main = (items.sort_values(["price", "order_item_id"], ascending=[False, True])
            .drop_duplicates("order_id").set_index("order_id")[["seller_id", "product_id"]])

    df = clean["orders"]
    df = df[(df["status"] == "delivered") & df["delivered_at"].notna()
            & (df["purchased_at"] >= start)
            & (df["purchased_at"] < pd.Timestamp(end) + pd.Timedelta(days=1))]
    df = df.merge(totals, on="order_id", how="left").merge(main, on="order_id", how="left")
    df = df.merge(clean["reviews"][["order_id", "review_score"]], on="order_id", how="left")
    place = ["state", "region", "lat", "lng"]
    df = df.merge(clean["customers"][["customer_id", "customer_unique_id", *place]]
                  .rename(columns={c: f"customer_{c}" for c in place}), on="customer_id", how="left")
    df = df.merge(clean["sellers"][["seller_id", *place]]
                  .rename(columns={c: f"seller_{c}" for c in place}), on="seller_id", how="left")
    df = df.merge(clean["products"][["product_id", "category"]], on="product_id", how="left")

    days = lambda a, b: (df[b] - df[a]).dt.total_seconds() / 86400
    day = lambda c: df[c].dt.normalize()
    df["total_days"] = days("purchased_at", "delivered_at")
    df["promised_days"] = (day("promised_date") - day("purchased_at")).dt.days
    df["approval_days"] = days("purchased_at", "approved_at")
    df["seller_days"] = days("approved_at", "handed_to_carrier_at")
    df["transit_days"] = days("handed_to_carrier_at", "delivered_at")
    # Impossible sequences (a negative stage) or missing stamps: blank all three stages
    stages = ["approval_days", "seller_days", "transit_days"]
    valid = df[stages].notna().all(axis=1) & (df[stages] >= 0).all(axis=1)
    df["has_valid_stages"] = valid
    df.loc[~valid, stages] = np.nan
    # Late = delivered on a calendar day AFTER the promised day
    df["delay_days"] = (day("delivered_at") - day("promised_date")).dt.days
    df["is_late"] = (df["delay_days"] > 0).astype(int)
    df["seller_overrun_days"] = (day("handed_to_carrier_at") - day("dispatch_deadline")).dt.days
    df["delay_cause"] = classify_delay(df["delay_days"], df["seller_overrun_days"])
    df["distance_km"] = haversine_km(df["seller_lat"], df["seller_lng"],
                                     df["customer_lat"], df["customer_lng"])
    return df.reset_index(drop=True)
