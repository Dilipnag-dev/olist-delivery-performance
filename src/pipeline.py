"""Run the whole ETL:  python src/pipeline.py            (files + SQL Server)
                       python src/pipeline.py --skip-sql (files only)"""
import argparse
import sys

from config import PROCESSED_DIR, WINDOW_END, WINDOW_START
from extract import download_raw_files, read_raw
from load import build_warehouse, load_staging
from quality import run_checks
from transform import build_delivery_table, transform_all


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--skip-sql", action="store_true", help="do not load SQL Server")
    args = parser.parse_args()

    print("1/5 Extract")
    download_raw_files()
    raw = read_raw()

    print("2/5 Transform")
    clean = transform_all(raw)
    delivery = build_delivery_table(clean, WINDOW_START, WINDOW_END)
    PROCESSED_DIR.mkdir(parents=True, exist_ok=True)
    for name, df in {**clean, "delivery": delivery}.items():
        df.to_csv(PROCESSED_DIR / f"{name}.csv", index=False)
        print(f"  {name:<12} {len(df):>8,} rows")

    print("3/5 Data-quality checks")
    report = run_checks(clean, delivery)
    print(report.to_string(index=False))
    if (report["result"] == "FAIL").any():
        sys.exit("Stopped: a data-quality rule failed. Nothing was loaded to SQL Server.")

    if args.skip_sql:
        print("SQL Server steps skipped.")
        return
    print("4/5 Load staging tables")
    load_staging(clean)
    print("5/5 Build warehouse")
    print(build_warehouse().to_string(index=False))
    print("Done. The warehouse is ready for Power BI.")


if __name__ == "__main__":
    main()
