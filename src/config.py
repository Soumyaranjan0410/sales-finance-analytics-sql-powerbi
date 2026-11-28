"""Central paths and constants for the pipeline."""
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parent.parent

SQL_DIR = PROJECT_ROOT / "sql"
ANALYSIS_SQL_DIR = SQL_DIR / "analysis"

DATA_DIR = PROJECT_ROOT / "data"
RAW_DIR = DATA_DIR / "raw"                    # synthetic "source system" extracts
WAREHOUSE_PATH = DATA_DIR / "warehouse.db"    # SQLite star schema
POWERBI_DIR = DATA_DIR / "powerbi"            # star schema CSVs for Power BI import

OUTPUT_DIR = PROJECT_ROOT / "outputs"
RESULTS_DIR = OUTPUT_DIR / "results"          # analysis query results (CSV)
CHARTS_DIR = OUTPUT_DIR / "charts"            # matplotlib charts (PNG)

SEED = 42
START_DATE = "2023-01-01"
END_DATE = "2025-12-31"

STAR_TABLES = [
    "dim_date",
    "dim_region",
    "dim_product",
    "dim_customer",
    "fact_sales",
    "fact_budget",
]
