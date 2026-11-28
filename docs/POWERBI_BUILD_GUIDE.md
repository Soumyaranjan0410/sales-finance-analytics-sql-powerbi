# Power BI build guide

Step-by-step instructions for building `SalesFinance.pbix` on top of this repo's star schema.
The `.pbix` is not committed. It is a binary file, and anyone can rebuild it from these steps in about an hour.

> **Screenshots:** every `TODO: add screenshot` placeholder below marks a screenshot to capture from Power BI
> Desktop once the report is built. Save them in `docs/images/` with the file names shown.

---

## 1. Load the data

1. Run `python run_all.py`. This writes the six star schema CSVs to `data/powerbi/`.
2. In Power BI Desktop: **Home > Transform data**, create the `DataFolder` parameter and the queries from
   [POWER_QUERY_STEPS.md](POWER_QUERY_STEPS.md) (Option A: import the star schema).
3. **Close & Apply.** Expected row counts: `fact_sales` 15,058 · `fact_budget` 1,152 · `dim_date` 1,461 ·
   `dim_customer` 420 · `dim_product` 39 · `dim_region` 8.

> TODO: add screenshot (`docs/images/01_power_query_editor.png`): Power Query editor with the six queries and the `DataFolder` parameter

---

## 2. Model relationships

Open **Model view**. Turn off auto-detect first (*File > Options > Current file > Data load > Relationships*),
then create these relationships by hand:

| From (many side) | To (one side) | Cardinality | Cross-filter | Active |
|---|---|---|---|---|
| `fact_sales[date_key]` | `dim_date[date_key]` | Many-to-one | Single | **Yes** |
| `fact_sales[ship_date_key]` | `dim_date[date_key]` | Many-to-one | Single | No (used by `USERELATIONSHIP`) |
| `fact_sales[product_key]` | `dim_product[product_key]` | Many-to-one | Single | Yes |
| `fact_sales[customer_key]` | `dim_customer[customer_key]` | Many-to-one | Single | Yes |
| `fact_sales[region_key]` | `dim_region[region_key]` | Many-to-one | Single | Yes |
| `fact_budget[date_key]` | `dim_date[date_key]` | Many-to-one | Single | Yes |
| `fact_budget[region_key]` | `dim_region[region_key]` | Many-to-one | Single | Yes |

Notes:

* **No relationship** between `fact_budget[category]` and `dim_product`. The budget is set per category, not per
  product. The `Budget Sales` measure passes the category filter across with `TREATAS` (see
  [DAX_MEASURES.md §3](DAX_MEASURES.md#3-budget-vs-actual)).
* `dim_customer[home_region_key]` is **not** related to `dim_region`. That would create a second path from
  `fact_sales` to `dim_region` and make the model ambiguous. Region filtering goes through `fact_sales[region_key]`,
  which the SQL load sets from the customer's home region.
* Keep every cross-filter **single-direction**. Bi-directional filters are not needed anywhere in this model.

**Housekeeping in Model view**

* Mark `dim_date` as the date table (`full_date`).
* Hide all key columns (`*_key`) and both fact tables' raw columns that are only used through measures
  (`unit_price`, `unit_cost`, `discount_pct`, and so on). Report users should drag measures, not columns.
* Sort by column: `month_name` and `month_short` by `month`, `day_name` by `day_of_week`,
  `quarter_label` by `quarter`.
* Data categories: none needed (the regions are fictional, so there is no map visual).
* Hierarchy on `dim_date`: `year` > `quarter_label` > `month_name` > `full_date`.
* Hierarchy on `dim_product`: `category` > `subcategory` > `product_name`.
* Create the `_Measures` table and add the measures from [DAX_MEASURES.md](DAX_MEASURES.md), using display folders
  `Sales`, `Time Intelligence`, `Budget`, `Ranking`.

> TODO: add screenshot (`docs/images/02_model_view.png`): Model view showing the star schema: two fact tables in the centre, four dimensions around them, inactive ship-date relationship shown dashed

---

## 3. Report pages

Canvas 1280 × 720. One theme for the whole report. Suggested colours: categorical
`#257DE0, #F47230, #00B894, #F2A600`, positive variance `#257DE0`, negative variance `#EC4647`, text `#191919`,
secondary text `#666666`. Put the slicer row across the top of every page, and sync slicers across pages
(*View > Sync slicers*).

**Shared slicers:** `dim_date[year]` (dropdown, default = latest year), `dim_region[region]`,
`dim_customer[segment]`, `dim_product[category]`.

### Page 1: Executive overview

| Visual | Fields |
|---|---|
| 5 KPI cards | `Total Sales`, `Gross Margin %`, `Sales YoY %`, `Budget Variance %`, `Orders`. Use `YoY Label` as the subtitle of the sales card |
| Line chart: Sales vs PY | X: `dim_date[month_short]`; Y: `Total Sales`, `Sales PY` |
| Clustered bar: Sales by region | Y: `dim_region[region]`; X: `Total Sales`; tooltip: `Gross Margin %`, `Budget Variance %` |
| Bar chart: Sales by category | Y: `dim_product[category]`; X: `Total Sales`; data labels on |
| Line chart: Running total | X: `dim_date[full_date]` (continuous); Y: `Sales Running Total (Selected)` |

> TODO: add screenshot (`docs/images/03_page_executive_overview.png`): Executive overview page

### Page 2: Budget vs actual

| Visual | Fields |
|---|---|
| KPI cards | `Budget Sales`, `Total Sales`, `Budget Variance`, `Budget Achievement %` |
| Line chart: Actual vs budget | X: `dim_date[month_short]`; Y: `Total Sales`, `Budget Sales` (budget as a dashed line) |
| Matrix: Variance by region × category | Rows: `dim_region[region]` > `dim_region[territory]`; Columns: `dim_product[category]`; Values: `Budget Variance`, `Budget Variance %`. Conditional formatting: font colour by field value `Variance Colour` |
| Waterfall: Variance bridge | Category: `dim_region[region]`; Y: `Budget Variance` (shows how each region adds to the total gap) |
| Column chart: YTD variance | X: `dim_date[month_short]`; Y: `Budget Variance YTD` |

> TODO: add screenshot (`docs/images/04_page_budget_vs_actual.png`): Budget vs actual page with variance matrix and waterfall

### Page 3: Products & customers

| Visual | Fields |
|---|---|
| What-if parameter | `Top N` (1–10, default 5), shown as a slider |
| Table: Top N products | `dim_product[category]`, `dim_product[product_name]`, `Total Sales`, `Gross Margin %`, `Product Sales Rank`; visual filter `Is Top N Product = 1` |
| Card | `Top N Share %` |
| Scatter: Discount vs margin | Details: `dim_product[product_name]`; X: `Discount %`; Y: `Gross Margin %`; size: `Total Sales` |
| Customer Pareto (two stacked visuals) | Top: column chart, X `dim_customer[customer_name]` sorted by `Total Sales` descending, Y `Total Sales`. Below it, same X axis: line chart of `Customer Cumulative Share %`. Use two visuals rather than one chart with a secondary axis |
| Segment mix by region | 100% stacked bar: Y `dim_region[region]`, legend `dim_customer[segment]`, values `Total Sales` |

> TODO: add screenshot (`docs/images/05_page_products_customers.png`): Products & customers page with Top N slider and Pareto chart

### Page 4: Order detail (drill-through)

* Drill-through fields: `dim_customer[customer_name]`, `dim_product[product_name]`.
* Table: `fact_sales[order_id]`, `dim_date[full_date]`, `dim_product[product_name]`, `quantity`, `Total Sales`,
  `Gross Margin %`, `Discount %`.
* Card: `Sales by Ship Date` vs `Total Sales`, to show how the inactive relationship changes the result.
* Keep the automatic **Back** button.

> TODO: add screenshot (`docs/images/06_page_drillthrough.png`): Drill-through page for one customer

---

## 4. Finishing touches

* **Tooltips page:** a small 320 × 240 page with `Total Sales`, `Sales YoY %` and `Gross Margin %`. Set it as the
  report tooltip for the region and category visuals.
* **Bookmarks:** "Reset filters" bookmark linked to a button on each page.
* **Accessibility:** alt text on every visual. Never use colour as the only signal: show +/- in the number format
  (`+0.0%;-0.0%`) as well as the red/blue variance colour. Check that tab order follows reading order.
* **Performance Analyzer:** every visual should render in under 500 ms on this dataset. If one doesn't, check for
  measures iterating over `fact_sales` without need.
* **Row-level security (optional demo):** role `Regional Manager` with the filter `dim_region[region] = "West"` on
  `dim_region`. Test it with *Modeling > View as*. The budget follows the region filter through its
  relationship.

---

## 5. Reconcile with the SQL results

Before publishing, check a few numbers against `outputs/results/`. With matching filters, they should agree to the cent:

| Power BI | SQL result file |
|---|---|
| `Total Sales` by year | sum of `net_sales` by `year` in `q01_monthly_sales_running_totals.csv` |
| `Sales YoY %` by category, latest year | `yoy_pct` in `q02_yoy_growth_by_category.csv` |
| `Budget Variance %` by region, latest year | `q03_budget_vs_actual_monthly.csv` summed by region |
| Top 3 products per category | `q05_top_products_per_category.csv` |

> TODO: add screenshot (`docs/images/07_reconciliation.png`): side-by-side of a Power BI matrix and the matching SQL result
