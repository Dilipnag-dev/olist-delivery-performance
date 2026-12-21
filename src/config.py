"""Settings for the pipeline. SERVER is the only value you normally change."""
from pathlib import Path

# The "Server name" you type in SSMS. Usual values:
#   r"localhost\SQLEXPRESS"   SQL Server Express
#   "localhost"               SQL Server Developer edition
SERVER = r"DEEPU\SQLEXPRESS"
DATABASE = "OlistDelivery"

ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = ROOT / "data" / "raw"
PROCESSED_DIR = ROOT / "data" / "processed"

# Olist's own public GitHub repository
BASE_URL = "https://raw.githubusercontent.com/olist/work-at-olist-data/master/datasets/"

# file name -> number of rows expected (used to catch a broken download)
RAW_FILES = {
    "olist_orders_dataset.csv": 99_441,
    "olist_order_items_dataset.csv": 112_650,
    "olist_order_reviews_dataset.csv": 99_224,
    "olist_customers_dataset.csv": 99_441,
    "olist_sellers_dataset.csv": 3_095,
    "olist_products_dataset.csv": 32_951,
    "olist_geolocation_dataset.csv": 1_000_163,
    "product_category_name_translation.csv": 71,
}

# Analysis window. 2016 has only 267 delivered orders spread over broken months.
WINDOW_START = "2017-01-01"
WINDOW_END = "2018-08-31"
