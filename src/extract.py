"""EXTRACT: download the raw CSV files and confirm they are complete."""
import urllib.request

import pandas as pd

from config import BASE_URL, RAW_DIR, RAW_FILES


def download_raw_files() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    for name in RAW_FILES:
        target = RAW_DIR / name
        if target.exists():
            print(f"  already here   {name}")
            continue
        print(f"  downloading    {name}")
        partial = target.with_suffix(".part")
        urllib.request.urlretrieve(BASE_URL + name, partial)
        partial.replace(target)  # a half-finished download never looks complete


def read_raw() -> dict[str, pd.DataFrame]:
    """Read every raw file. Some files lost the leading zero in their zip codes
    (1310 instead of 01310), so every zip prefix is padded back to 5 digits."""
    frames = {}
    for name, expected in RAW_FILES.items():
        header = pd.read_csv(RAW_DIR / name, nrows=0).columns
        zip_cols = {c: str for c in header if "zip_code" in c}
        df = pd.read_csv(RAW_DIR / name, dtype=zip_cols)
        if len(df) != expected:
            raise ValueError(f"{name}: expected {expected:,} rows, found {len(df):,}. "
                             "Delete the file and run the pipeline again.")
        for col in zip_cols:
            df[col] = df[col].str.zfill(5)
        key = name.removesuffix(".csv").removeprefix("olist_").removesuffix("_dataset")
        frames[key] = df
    return frames
