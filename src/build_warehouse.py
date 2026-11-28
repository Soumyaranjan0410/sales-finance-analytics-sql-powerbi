"""Load raw CSVs into SQLite staging, build the star schema, validate, export for Power BI."""
from __future__ import annotations

import sqlite3
from pathlib import Path

import pandas as pd

from src.config import POWERBI_DIR, RAW_DIR, SQL_DIR, STAR_TABLES, WAREHOUSE_PATH

STAGING = {  # raw csv name -> staging table
    "regions": "stg_regions",
    "products": "stg_products",
    "customers": "stg_customers",
    "orders": "stg_orders",
    "budget": "stg_budget",
}


def run_sql_file(con: sqlite3.Connection, path: Path) -> None:
    con.executescript(path.read_text(encoding="utf-8"))


def load_staging(con: sqlite3.Connection, raw_dir: Path) -> dict[str, int]:
    counts = {}
    for name, table in STAGING.items():
        # read everything as text: the SQL layer owns typing/cleaning, like a real staging area
        df = pd.read_csv(raw_dir / f"{name}.csv", dtype=str, keep_default_na=False)
        df = df.replace({"": None})
        df.to_sql(table, con, if_exists="append", index=False)
        counts[table] = len(df)
    return counts


def run_quality_checks(con: sqlite3.Connection) -> pd.DataFrame:
    sql = (SQL_DIR / "03_data_quality_checks.sql").read_text(encoding="utf-8")
    checks = pd.read_sql_query(sql, con)
    failed = checks[checks["failed_rows"] != 0]
    if not failed.empty:
        raise RuntimeError(f"Data quality checks failed:\n{failed.to_string(index=False)}")
    return checks


def export_star_schema(con: sqlite3.Connection, export_dir: Path) -> dict[str, int]:
    export_dir.mkdir(parents=True, exist_ok=True)
    counts = {}
    for table in STAR_TABLES:
        df = pd.read_sql_query(f"SELECT * FROM {table}", con)
        df.to_csv(export_dir / f"{table}.csv", index=False)
        counts[table] = len(df)
    return counts


def build_warehouse(raw_dir: Path = RAW_DIR, db_path: Path = WAREHOUSE_PATH,
                    export_dir: Path = POWERBI_DIR) -> dict:
    db_path.parent.mkdir(parents=True, exist_ok=True)
    if db_path.exists():
        db_path.unlink()
    con = sqlite3.connect(db_path)
    try:
        con.execute("PRAGMA foreign_keys = ON")
        run_sql_file(con, SQL_DIR / "01_create_schema.sql")
        staged = load_staging(con, raw_dir)
        run_sql_file(con, SQL_DIR / "02_load_star_schema.sql")
        con.commit()
        checks = run_quality_checks(con)
        exported = export_star_schema(con, export_dir)
    finally:
        con.close()
    return {"staged": staged, "star": exported, "checks": checks}


if __name__ == "__main__":
    result = build_warehouse()
    print("Staging rows:", result["staged"])
    print("Star schema rows:", result["star"])
    print(result["checks"].to_string(index=False))
