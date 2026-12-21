"""LOAD: write the clean tables to SQL Server and run the warehouse procedure."""
import pandas as pd

from config import DATABASE, SERVER

TABLES = ["customers", "sellers", "products", "orders", "order_items", "reviews"]


def get_engine():
    import pyodbc
    from sqlalchemy import create_engine
    from sqlalchemy.engine import URL

    drivers = sorted(d for d in pyodbc.drivers() if d.startswith("ODBC Driver") and "SQL Server" in d)
    if not drivers:
        raise RuntimeError("No SQL Server ODBC driver found. Install 'ODBC Driver 18 for SQL Server' "
                           "from Microsoft, then run this again.")
    url = URL.create("mssql+pyodbc", query={"odbc_connect": (
        f"DRIVER={{{drivers[-1]}}};SERVER={SERVER};DATABASE={DATABASE};"
        "Trusted_Connection=yes;Encrypt=yes;TrustServerCertificate=yes")})
    return create_engine(url, fast_executemany=True)


def load_staging(clean: dict[str, pd.DataFrame]) -> None:
    from sqlalchemy import text

    engine = get_engine()
    with engine.begin() as con:  # one transaction: all tables load, or none do
        for name in TABLES:
            con.execute(text(f"TRUNCATE TABLE stg.{name}"))
            clean[name].to_sql(name, con, schema="stg", if_exists="append", index=False, chunksize=10_000)
            print(f"  stg.{name:<12} {len(clean[name]):>8,} rows")


def build_warehouse() -> pd.DataFrame:
    """Run the stored procedure, then return what it wrote to the log table."""
    from sqlalchemy import text

    engine = get_engine()
    with engine.begin() as con:
        con.execute(text("EXEC etl.usp_load_warehouse"))
    return pd.read_sql("SELECT table_name, row_count FROM etl.load_log "
                       "WHERE batch_id = (SELECT MAX(batch_id) FROM etl.load_log) "
                       "ORDER BY log_id", engine)
