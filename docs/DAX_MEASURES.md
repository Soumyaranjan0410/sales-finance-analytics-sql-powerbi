# DAX measures

Measures for the Power BI model built on the star schema in `data/powerbi/`.
Table and column names match the CSV exports exactly.

**Before you start**

* Put all measures in an empty `_Measures` table (Enter data > empty table, then hide its column).
* Mark `dim_date` as the date table (Table tools > Mark as date table > `full_date`).
  Time intelligence functions need a contiguous date column, and `dim_date` covers whole calendar years.
* Set the format string on each measure (currency, `0.0%`, and so on) instead of wrapping it in `FORMAT()`, so values stay numeric.
* The relationships these measures expect are listed in [POWERBI_BUILD_GUIDE.md](POWERBI_BUILD_GUIDE.md#2-model-relationships).

---

## 1. Base measures

```dax
Total Sales =
SUM ( fact_sales[net_sales] )
```

```dax
Gross Sales =
SUM ( fact_sales[gross_sales] )
```

```dax
Discount Amount =
SUM ( fact_sales[discount_amount] )
```

```dax
Discount % =
DIVIDE ( [Discount Amount], [Gross Sales] )
```

```dax
Total COGS =
SUM ( fact_sales[cogs] )
```

```dax
Gross Margin =
[Total Sales] - [Total COGS]
```

```dax
Gross Margin % =
DIVIDE ( [Gross Margin], [Total Sales] )
```

```dax
Units Sold =
SUM ( fact_sales[quantity] )
```

```dax
Orders =
DISTINCTCOUNT ( fact_sales[order_id] )
```

```dax
Average Order Value =
DIVIDE ( [Total Sales], [Orders] )
```

```dax
Active Customers =
DISTINCTCOUNT ( fact_sales[customer_key] )
```

`DIVIDE` returns BLANK instead of an error when the denominator is 0 or BLANK, so cards and matrices stay clean.

---

## 2. Time intelligence

### Helper column: dates that have sales

`dim_date` runs to 31-Dec-2026 because some 2025 orders ship in January 2026. Without a guard, prior-year
measures show 2025 values against empty 2026 dates. Add this **calculated column** to `dim_date`:

```dax
DateWithSales =
dim_date[date_key] <= MAX ( fact_sales[date_key] )
```

`date_key` is a `yyyymmdd` integer, so comparing keys is the same as comparing dates. A calculated column has no
filter context, so `MAX` reads the whole fact table. Hide the column; the measures below use it.

### Year-to-date, quarter-to-date, month-to-date

```dax
Sales YTD =
TOTALYTD ( [Total Sales], dim_date[full_date] )
```

```dax
Sales QTD =
TOTALQTD ( [Total Sales], dim_date[full_date] )
```

```dax
Sales MTD =
TOTALMTD ( [Total Sales], dim_date[full_date] )
```

Fiscal year-to-date. The fiscal year runs April to March, so it ends on 31 March:

```dax
Sales FYTD =
TOTALYTD ( [Total Sales], dim_date[full_date], "3/31" )
```

### Prior year and YoY

```dax
Sales PY =
CALCULATE (
    [Total Sales],
    CALCULATETABLE (
        SAMEPERIODLASTYEAR ( dim_date[full_date] ),
        dim_date[DateWithSales] = TRUE ()
    )
)
```

The inner `CALCULATETABLE` keeps only dates that have sales before shifting back a year. A partial current
year is then compared with the **same partial period** last year, not the whole prior year.

```dax
Sales YoY =
IF (
    NOT ISBLANK ( [Total Sales] ) && NOT ISBLANK ( [Sales PY] ),
    [Total Sales] - [Sales PY]
)
```

```dax
Sales YoY % =
DIVIDE ( [Sales YoY], [Sales PY] )
```

```dax
Sales PYTD =
CALCULATE (
    [Sales YTD],
    CALCULATETABLE (
        SAMEPERIODLASTYEAR ( dim_date[full_date] ),
        dim_date[DateWithSales] = TRUE ()
    )
)
```

```dax
Sales YTD YoY % =
DIVIDE ( [Sales YTD] - [Sales PYTD], [Sales PYTD] )
```

```dax
Gross Margin % PY =
CALCULATE ( [Gross Margin %], SAMEPERIODLASTYEAR ( dim_date[full_date] ) )
```

```dax
Gross Margin % Change (pts) =
IF ( NOT ISBLANK ( [Gross Margin % PY] ), [Gross Margin %] - [Gross Margin % PY] )
```

### Running total and rolling windows

Running total across all time, up to the last date in the current filter context:

```dax
Sales Running Total =
VAR _lastVisibleDate = MAX ( dim_date[full_date] )
RETURN
    CALCULATE (
        [Total Sales],
        dim_date[full_date] <= _lastVisibleDate,
        REMOVEFILTERS ( dim_date )
    )
```

Running total that respects slicers on the date page (for example, a year range slicer):

```dax
Sales Running Total (Selected) =
VAR _lastVisibleDate = MAX ( dim_date[full_date] )
RETURN
    CALCULATE (
        [Total Sales],
        dim_date[full_date] <= _lastVisibleDate,
        ALLSELECTED ( dim_date )
    )
```

Rolling 3-month and rolling 12-month sales:

```dax
Sales Rolling 3M =
CALCULATE (
    [Total Sales],
    DATESINPERIOD ( dim_date[full_date], MAX ( dim_date[full_date] ), -3, MONTH )
)
```

```dax
Sales Rolling 12M =
CALCULATE (
    [Total Sales],
    DATESINPERIOD ( dim_date[full_date], MAX ( dim_date[full_date] ), -12, MONTH )
)
```

### Role-playing date: sales by ship date

`fact_sales[ship_date_key]` → `dim_date[date_key]` is an **inactive** relationship. Turn it on per measure:

```dax
Sales by Ship Date =
CALCULATE (
    [Total Sales],
    USERELATIONSHIP ( fact_sales[ship_date_key], dim_date[date_key] )
)
```

---

## 3. Budget vs actual

`fact_budget` has one row per **month × territory × category**. It is related to `dim_date` (first day of each
month) and to `dim_region`. Category is a plain text column, not a key, because the budget is not set per product.
`TREATAS` passes the product category filter across to the budget:

```dax
Budget Sales =
CALCULATE (
    SUM ( fact_budget[budget_net_sales] ),
    TREATAS ( VALUES ( dim_product[category] ), fact_budget[category] )
)
```

```dax
Budget Gross Margin =
CALCULATE (
    SUM ( fact_budget[budget_gross_margin] ),
    TREATAS ( VALUES ( dim_product[category] ), fact_budget[category] )
)
```

```dax
Budget Variance =
IF ( NOT ISBLANK ( [Budget Sales] ), [Total Sales] - [Budget Sales] )
```

```dax
Budget Variance % =
DIVIDE ( [Budget Variance], [Budget Sales] )
```

```dax
Budget Achievement % =
DIVIDE ( [Total Sales], [Budget Sales] )
```

```dax
Gross Margin Variance =
IF ( NOT ISBLANK ( [Budget Gross Margin] ), [Gross Margin] - [Budget Gross Margin] )
```

```dax
Budget Sales YTD =
TOTALYTD ( [Budget Sales], dim_date[full_date] )
```

```dax
Budget Variance YTD =
[Sales YTD] - [Budget Sales YTD]
```

Colour for conditional formatting (Format > Data colours > fx > Field value). Pair it with a +/- sign or an
icon so the colour is never the only signal:

```dax
Variance Colour =
SWITCH (
    TRUE (),
    ISBLANK ( [Budget Variance] ), BLANK (),
    [Budget Variance] >= 0, "#257DE0",   -- ahead of budget
    "#EC4647"                            -- behind budget
)
```

**Caveats**

* The budget is monthly. On a daily visual the whole month's budget lands on the 1st. Show budget measures only at
  month level or above.
* Filtering on a single product or subcategory still returns the whole **category** budget, because `TREATAS`
  passes the category, and the budget has no finer level. If you need to stop that, wrap the measure in
  `IF ( ISFILTERED ( dim_product[product_name] ) || ISFILTERED ( dim_product[subcategory] ), BLANK (), ... )`.
* Alternative design: add a small `dim_category` table and relate both `dim_product` and `fact_budget` to it.
  That is cleaner if many measures need the budget. `TREATAS` keeps the model to the six tables in the brief.

---

## 4. Ranking and top N

```dax
Product Sales Rank =
IF (
    ISINSCOPE ( dim_product[product_name] ),
    RANKX ( ALLSELECTED ( dim_product[product_name] ), [Total Sales], , DESC, DENSE )
)
```

Top N products within whatever category is in context. Use it with a What-if parameter `Top N` (whole number, 1–10)
and put it as a visual-level filter "is 1":

```dax
Is Top N Product =
VAR _n = SELECTEDVALUE ( 'Top N'[Top N Value], 5 )
VAR _topProducts =
    TOPN ( _n, ALLSELECTED ( dim_product[product_name] ), [Total Sales], DESC )
RETURN
    IF ( SELECTEDVALUE ( dim_product[product_name] ) IN SELECTCOLUMNS ( _topProducts, "p", dim_product[product_name] ), 1, 0 )
```

Sales of the top N products, for a single card (for example "Top 5 = 42% of sales"):

```dax
Top N Products Sales =
VAR _n = SELECTEDVALUE ( 'Top N'[Top N Value], 5 )
RETURN
    CALCULATE (
        [Total Sales],
        TOPN ( _n, ALLSELECTED ( dim_product[product_name] ), [Total Sales], DESC )
    )
```

```dax
Top N Share % =
DIVIDE ( [Top N Products Sales], CALCULATE ( [Total Sales], ALLSELECTED ( dim_product[product_name] ) ) )
```

---

## 5. Share of total and customer Pareto

```dax
% of Total Sales =
DIVIDE ( [Total Sales], CALCULATE ( [Total Sales], ALLSELECTED () ) )
```

```dax
% of Category Sales =
DIVIDE (
    [Total Sales],
    CALCULATE ( [Total Sales], ALLSELECTED ( dim_product[product_name], dim_product[subcategory], dim_product[brand] ) )
)
```

Cumulative share of customers ranked by sales. This is the DAX version of `sql/analysis/q07_customer_pareto_abc.sql`:

```dax
Customer Cumulative Share % =
VAR _currentSales = [Total Sales]
VAR _allCustomers =
    ADDCOLUMNS ( ALLSELECTED ( dim_customer[customer_code] ), "@sales", [Total Sales] )
VAR _runningSales =
    SUMX ( FILTER ( _allCustomers, [@sales] >= _currentSales ), [@sales] )
RETURN
    IF (
        NOT ISBLANK ( _currentSales ),
        DIVIDE ( _runningSales, SUMX ( _allCustomers, [@sales] ) )
    )
```

```dax
Customer ABC Class =
VAR _share = [Customer Cumulative Share %]
VAR _ownShare = DIVIDE ( [Total Sales], CALCULATE ( [Total Sales], ALLSELECTED ( dim_customer ) ) )
RETURN
    SWITCH (
        TRUE (),
        ISBLANK ( _share ), BLANK (),
        _share - _ownShare < 0.80, "A",
        _share - _ownShare < 0.95, "B",
        "C"
    )
```

Customers that tie on sales get the same cumulative share. The SQL version breaks ties by `customer_code`, so the two
can differ slightly when sales are equal.

---

## 6. Dynamic labels

```dax
Selected Period Label =
VAR _min = MIN ( dim_date[full_date] )
VAR _max = MAX ( dim_date[full_date] )
RETURN
    FORMAT ( _min, "mmm yyyy" ) & " – " & FORMAT ( _max, "mmm yyyy" )
```

```dax
YoY Label =
VAR _yoy = [Sales YoY %]
RETURN
    IF ( ISBLANK ( _yoy ), "No prior year", FORMAT ( _yoy, "+0.0%;-0.0%" ) & " vs PY" )
```

Use these in card subtitles and as dynamic visual titles (Format > Title > fx).

---

## Checking against the SQL results

Each SQL output in `outputs/results/` is a reference for one group of measures. With the same filters, the numbers should match to the cent:

| SQL result | DAX check |
|---|---|
| `q01` `net_sales`, `ytd_net_sales`, `yoy_pct` | `Total Sales`, `Sales YTD`, `Sales YoY %` by `dim_date[year_month]` |
| `q02` `yoy_pct`, `share_of_year_pct` | `Sales YoY %`, `% of Total Sales` by year and category |
| `q03` `variance`, `ytd_variance` | `Budget Variance`, `Budget Variance YTD` by year, month and region |
| `q05` top 3 | `Is Top N Product` with Top N = 3, year = latest |
| `q07` `cumulative_share_pct`, `abc_class` | `Customer Cumulative Share %`, `Customer ABC Class` |
