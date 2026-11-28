"""Run the full pipeline end to end.

    python run_all.py

1. generate seeded synthetic raw data           -> data/raw/*.csv
2. build the SQLite star schema + DQ checks     -> data/warehouse.db
3. export star schema tables for Power BI       -> data/powerbi/*.csv
4. run the SQL analysis queries + draw charts   -> outputs/results/*.csv, outputs/charts/*.png
"""
from __future__ import annotations

import time

from src.build_warehouse import build_warehouse
from src.config import CHARTS_DIR, POWERBI_DIR, RAW_DIR, RESULTS_DIR, WAREHOUSE_PATH
from src.generate_data import generate
from src.run_analysis import run_analysis


def main() -> None:
    t0 = time.perf_counter()

    print("[1/3] Generating synthetic source data ...")
    raw = generate()
    for name, df in raw.items():
        print(f"      {name:<10} {len(df):>7,} rows")

    print("[2/3] Building star schema in SQLite ...")
    wh = build_warehouse()
    for table, n in wh["star"].items():
        print(f"      {table:<13} {n:>7,} rows")
    print(f"      {len(wh['checks'])} data quality checks passed")

    print("[3/3] Running SQL analysis and drawing charts ...")
    out = run_analysis()
    s = out["summary"]
    y = s["latest_year"]
    print(f"      {len(out['results'])} queries exported")
    print()
    print("Key figures (synthetic data):")
    for year, v in s["net_sales_by_year"].items():
        print(f"  Net sales {year}: ${v:,.0f}  (gross margin {s['gross_margin_pct_by_year'][year]}%)")
    print(f"  {y} YoY growth: {s['latest_yoy_pct']:+.1f}%")
    print(f"  {y} variance vs budget: {s['latest_budget_variance_pct']:+.1f}%")
    print(f"  {y} variance by region: " +
          ", ".join(f"{k} {v:+.1f}%" for k, v in s["region_variance_pct"].items()))
    print(f"  Class A customers (80% of {y} sales): {s['class_a_customer_share_pct']}% of active customers")
    print()
    print(f"Outputs: {RAW_DIR}, {WAREHOUSE_PATH.name}, {POWERBI_DIR}, {RESULTS_DIR}, {CHARTS_DIR}")
    print(f"Done in {time.perf_counter() - t0:.1f}s")


if __name__ == "__main__":
    main()
