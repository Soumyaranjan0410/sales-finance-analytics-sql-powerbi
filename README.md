# Sales & Finance Analytics: SQL star schema + Power BI

A personal portfolio project. It takes messy sales and budget extracts, models them as a **star schema in SQL**,
answers common finance questions with **advanced SQL** (window functions, CTEs, YoY, running totals, budget vs
actual, top-N per group), and documents the **Power BI** layer: DAX measures, Power Query M, and a report build
guide.

> **All data in this repo is synthetic.** A seeded Python script generates it, and it describes a fictional
> electronics distributor. No real company, customer or employer data is used. Every number below comes from
> running the code on that synthetic data.

---

## Problem

A finance team usually wants the same few answers from sales data:

* How are sales and gross margin trending, month by month and year over year?
* Where are we against budget, and which region or category is causing the gap?
* Which products lead each category, and how concentrated is revenue across customers?
* How much margin do discounts cost us?

The raw extracts have the usual problems: duplicate lines from integrations, inconsistent casing and whitespace,
blank discounts, and a budget at a different grain (month × territory × category) from the sales (order line). This
project builds a model that handles all of that once, so both SQL and Power BI report the same numbers.

## Data

| Source file (generated) | Rows | Description |
|---|---:|---|
| `data/raw/orders.csv` | 15,118 | Order lines 2023-01-01 to 2025-12-31 (includes 60 injected duplicates) |
| `data/raw/customers.csv` | 420 | Fictional companies; segments Retail / Wholesale / E-commerce |
| `data/raw/products.csv` | 39 | 4 categories, 13 subcategories, 3 price tiers |
| `data/raw/regions.csv` | 8 | 8 territories in 4 regions (North, South, East, West) |
| `data/raw/budget.csv` | 1,152 | Monthly budget by territory × category |

`src/generate_data.py` (seed `42`) builds the data with:

* seasonality (November–December peak), weekday effects, ~6% yearly order growth, and price and cost inflation
  (3% and 2.5% a year);
* category mix shifting towards Networking and Accessories, and segment-specific discounts plus a November promotion;
* a **top-down budget**: prior-year actuals × a growth target (6–14% per territory), phased by planned seasonality;
* **one scripted scenario**: the West region loses about 22% of order volume from July 2025, and the budget doesn't
  expect it. This gives the budget-vs-actual analysis a real gap to find;
* **injected data-quality issues** for the load step to fix: duplicate order lines, `' laptops '` and `'E-COMMERCE '`
  style values, and blank discounts.

No public dataset is needed and nothing is downloaded. Everything runs offline.

## Tech stack

* **Python 3** (tested on 3.14): pandas, numpy, matplotlib; `sqlite3` and `unittest` from the standard library
* **SQL**: SQLite, written ANSI-style, with T-SQL equivalents noted ([docs/SQL_DIALECT_NOTES.md](docs/SQL_DIALECT_NOTES.md))
* **Power BI**: DAX, Power Query (M), report design (documentation only; the `.pbix` is not committed)

## Star schema

```
                      dim_date
                     /        \
     order date (active)       month start
     ship date (inactive)        \
                   /              \
 dim_product ── fact_sales      fact_budget
                 /      \        /
     dim_customer      dim_region
```

`fact_budget.category` is plain text, not a key. In DAX it is matched to `dim_product.category` with `TREATAS`.

| Table | Grain | Rows |
|---|---|---:|
| `fact_sales` | one order line | 15,058 |
| `fact_budget` | month × territory × category | 1,152 |
| `dim_date` | one day, whole years 2023–2026 (calendar + Apr–Mar fiscal) | 1,461 |
| `dim_customer` | one customer | 420 |
| `dim_product` | one product | 39 |
| `dim_region` | one territory | 8 |

`sql/03_data_quality_checks.sql` runs 16 checks after every load: orphan keys, row reconciliation against staging,
`net = gross − discount`, `margin = net − cogs`, conformed category and segment values, and a gap-free calendar.
The build fails if any check fails.

## Project structure

```
sales-finance-analytics-sql-powerbi/
├── run_all.py                     # one command: generate -> build -> analyse
├── src/
│   ├── config.py                  # paths and constants
│   ├── generate_data.py           # seeded synthetic source data
│   ├── build_warehouse.py         # CSV -> SQLite staging -> star schema -> DQ checks -> Power BI CSVs
│   └── run_analysis.py            # runs sql/analysis/*.sql -> CSV results + charts
├── sql/
│   ├── 01_create_schema.sql       # staging + star schema DDL
│   ├── 02_load_star_schema.sql    # cleaning, dedupe, surrogate keys, recursive-CTE calendar
│   ├── 03_data_quality_checks.sql
│   └── analysis/                  # q01..q08 analysis queries
├── docs/
│   ├── DAX_MEASURES.md            # measures: totals, margin, time intelligence, budget, top N, Pareto
│   ├── POWER_QUERY_STEPS.md       # M code: import the star schema, or rebuild it from raw
│   ├── POWERBI_BUILD_GUIDE.md     # relationships, pages, visuals, screenshot placeholders
│   └── SQL_DIALECT_NOTES.md       # SQLite -> T-SQL
├── outputs/
│   ├── results/                   # query results (CSV, committed)
│   └── charts/                    # PNG charts (committed)
├── data/                          # generated, git-ignored: raw/, powerbi/, warehouse.db
└── tests/test_pipeline.py         # unittest end-to-end checks
```

## How to run

```powershell
python -m venv .venv
.venv\Scripts\Activate.ps1
pip install -r requirements.txt

python run_all.py          # whole pipeline, about 2 seconds
python -m unittest -v      # 11 tests, run in a temp folder
```

Individual steps: `python -m src.generate_data`, `python -m src.build_warehouse`, `python -m src.run_analysis`.

To build the Power BI report, import `data/powerbi/*.csv` and follow
[docs/POWERBI_BUILD_GUIDE.md](docs/POWERBI_BUILD_GUIDE.md).

## SQL analysis

| Query | Question | Techniques |
|---|---|---|
| `q01_monthly_sales_running_totals` | Monthly sales, YTD, cumulative, 3-month moving average, YoY | CTE, `SUM/AVG OVER (ROWS ...)`, `LAG(…, 12)` |
| `q02_yoy_growth_by_category` | Annual growth and mix by category | `LAG OVER (PARTITION BY)`, share of total |
| `q03_budget_vs_actual_monthly` | Budget vs actual by month × region, YTD variance | aggregate-then-join (no fan-out between facts), windowed YTD |
| `q04_budget_variance_region_category` | Worst variance cells, latest year | `RANK() OVER (PARTITION BY)` |
| `q05_top_products_per_category` | Top 3 products per category vs prior-year rank | `ROW_NUMBER` top-N per group, self-join on ranks |
| `q06_segment_region_margin` | Segment × region profitability | `SUM() OVER ()` grand total, `DENSE_RANK` |
| `q07_customer_pareto_abc` | Customer concentration, ABC classes | running share, `NTILE(10)` |
| `q08_discount_band_margin` | Margin by discount depth | `CASE` banding, conditional aggregation (pivot) |

## Results (from the synthetic data, seed 42)

Output of `python run_all.py`. These figures describe the generated dataset, not a real business.

| | 2023 | 2024 | 2025 |
|---|---:|---:|---:|
| Net sales | $8,487,549 | $9,426,358 | $9,831,906 |
| Gross margin % | 20.7% | 21.5% | 22.5% |

* **2025 net sales +4.3% YoY, but −4.9% vs budget.**
* **Variance by region (2025):** North +6.9%, South −2.4%, East −2.9%, **West −17.8%**. The analysis picks up the
  scripted West scenario. The worst single cell is West × Laptops at −32.7% (`q04`).
* **Category growth (2025 vs 2024):** Networking +18.1%, Monitors +9.1%, Accessories +6.9%, Laptops −6.9%.
* **Margin mix:** Wholesale is about 65% of net sales at a gross margin of about 19–20%, against 26–27% for Retail
  (`q06`). Gross margin falls from 28.8% on undiscounted lines to 11.3% on lines discounted 16% or more (`q08`).
  The rise in margin % from 2023 to 2025 comes from the generator's assumptions: a mix shift towards higher-margin
  categories, and prices rising faster than costs.
* **Customer concentration:** 35% of 2025's active customers (131 of 370) make up 80% of net sales (`q07`).

![Monthly net sales by year](outputs/charts/01_monthly_net_sales_by_year.png)
![Actual vs budget 2025](outputs/charts/02_actual_vs_budget_monthly.png)
![Budget variance by region](outputs/charts/03_budget_variance_by_region.png)
![Category YoY growth](outputs/charts/04_category_yoy_growth.png)
![Customer Pareto curve](outputs/charts/05_customer_pareto.png)

## Power BI report

The DAX measures, M queries and page layouts are documented in `docs/`. Screenshots will be added once the report
is built in Power BI Desktop:

* TODO: add screenshot: model view (star schema relationships)
* TODO: add screenshot: Executive overview page
* TODO: add screenshot: Budget vs actual page
* TODO: add screenshot: Products & customers page
* TODO: add screenshot: Drill-through page

## Limitations

* **Synthetic data.** The patterns (seasonality, growth, the West shock, discount behaviour) were designed into the
  generator. The analysis shows the method works; it does not discover anything about a real market.
* **Budget design.** The budget is derived from prior-year actuals. The 2023 baseline assumes 10% underlying growth,
  because there are no 2022 actuals.
* **SQLite.** `DECIMAL` columns are stored as floating point, so amounts are rounded to cents per line. A production
  build on SQL Server would use exact `DECIMAL` types and a columnstore fact table.
* **Customer region is static.** A customer's region is fixed (SCD type 1). A real model may need SCD type 2 history.
* **No `.pbix` committed.** The Power BI layer is documented, not shipped. The screenshots above are placeholders.

## License

[MIT](LICENSE) © 2026 Soumya Ranjan Mohanty
