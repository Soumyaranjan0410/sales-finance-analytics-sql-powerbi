# Power Query (M) steps

There are two ways to get data into Power BI:

| | Option A: import the star schema (recommended) | Option B: rebuild it in Power Query |
|---|---|---|
| Source | `data/powerbi/*.csv`, made by `run_all.py` | `data/raw/*.csv`, the "source system" extracts |
| Where the cleaning happens | SQL (`sql/02_load_star_schema.sql`) | M (below) |
| Use it when | a database or warehouse already owns the transformations | there is no database, or to show Power Query skills |

Both options give the same six tables with the same column names, so [DAX_MEASURES.md](DAX_MEASURES.md) works with either.

Paste each query into **Home > Transform data > New source > Blank query > Advanced editor**, and name the query as shown.

---

## 0. Parameter: data folder

Create a parameter so the file is portable (**Manage parameters > New**):

* Name: `DataFolder`
* Type: Text
* Current value: the full path to the project's `data\` folder, ending in a backslash, for example
  `C:\path\to\sales-finance-analytics-sql-powerbi\data\`

A small helper function reads a CSV the same way every time. Name it `fnReadCsv`:

```m
// fnReadCsv: read a UTF-8 CSV with headers from DataFolder
(relativePath as text) as table =>
let
    Source   = Csv.Document(
                   File.Contents(DataFolder & relativePath),
                   [Delimiter = ",", Encoding = 65001, QuoteStyle = QuoteStyle.Csv]
               ),
    Promoted = Table.PromoteHeaders(Source, [PromoteAllScalars = true])
in
    Promoted
```

---

## Option A: import the star schema CSVs

The data is already clean, so each query only sets column types. The `"en-US"` culture argument makes sure
`2025-03-01` and `1234.56` parse the same on any machine locale.

### dim_date

```m
let
    Source = fnReadCsv("powerbi\dim_date.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"date_key", Int64.Type}, {"full_date", type date}, {"year", Int64.Type},
        {"quarter", Int64.Type}, {"quarter_label", type text}, {"month", Int64.Type},
        {"month_name", type text}, {"month_short", type text}, {"year_month", type text},
        {"month_start_date", type date}, {"day_of_month", Int64.Type}, {"day_of_week", Int64.Type},
        {"day_name", type text}, {"is_weekend", type logical}, {"fiscal_year", Int64.Type},
        {"fiscal_quarter", Int64.Type}
    }, "en-US")
in
    Typed
```

`is_weekend` is stored as `0`/`1`. Converting it to `type logical` gives TRUE/FALSE, which reads better in slicers.

### dim_region, dim_product, dim_customer

```m
// dim_region
let
    Source = fnReadCsv("powerbi\dim_region.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"region_key", Int64.Type}, {"region_code", type text},
        {"territory", type text}, {"region", type text}
    }, "en-US")
in
    Typed
```

```m
// dim_product
let
    Source = fnReadCsv("powerbi\dim_product.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"product_key", Int64.Type}, {"product_code", type text}, {"product_name", type text},
        {"category", type text}, {"subcategory", type text}, {"brand", type text},
        {"list_price", Currency.Type}, {"standard_cost", Currency.Type}
    }, "en-US")
in
    Typed
```

```m
// dim_customer
let
    Source = fnReadCsv("powerbi\dim_customer.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"customer_key", Int64.Type}, {"customer_code", type text},
        {"customer_name", type text}, {"segment", type text}, {"home_region_key", Int64.Type}
    }, "en-US")
in
    Typed
```

### fact_sales, fact_budget

```m
// fact_sales
let
    Source = fnReadCsv("powerbi\fact_sales.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"sales_key", Int64.Type}, {"order_id", type text}, {"order_line", Int64.Type},
        {"date_key", Int64.Type}, {"ship_date_key", Int64.Type}, {"product_key", Int64.Type},
        {"customer_key", Int64.Type}, {"region_key", Int64.Type}, {"quantity", Int64.Type},
        {"unit_price", Currency.Type}, {"unit_cost", Currency.Type}, {"discount_pct", type number},
        {"gross_sales", Currency.Type}, {"discount_amount", Currency.Type}, {"net_sales", Currency.Type},
        {"cogs", Currency.Type}, {"gross_margin", Currency.Type}
    }, "en-US"),
    // the surrogate key is not used in any visual; drop it to save memory
    Removed = Table.RemoveColumns(Typed, {"sales_key"})
in
    Removed
```

```m
// fact_budget
let
    Source = fnReadCsv("powerbi\fact_budget.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"budget_key", Int64.Type}, {"date_key", Int64.Type}, {"region_key", Int64.Type},
        {"category", type text}, {"budget_net_sales", Currency.Type},
        {"budget_gross_margin", Currency.Type}
    }, "en-US"),
    Removed = Table.RemoveColumns(Typed, {"budget_key"})
in
    Removed
```

`Currency.Type` (Fixed decimal) stores four decimal places exactly. That avoids floating-point drift when summing
money across 15,000 rows.

---

## Option B: rebuild the star schema from the raw extracts

This option does in M what `sql/02_load_star_schema.sql` does in SQL. Staging queries read the raw files. For each
staging query, right-click > untick **Enable load**, so it feeds the model queries but does not become a table.

### 1. Staging queries (load disabled)

```m
// stg_orders
let
    Source = fnReadCsv("raw\orders.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"order_id", type text}, {"order_line", Int64.Type}, {"order_date", type date},
        {"ship_date", type date}, {"customer_code", type text}, {"product_code", type text},
        {"quantity", Int64.Type}, {"unit_price", type number}, {"unit_cost", type number},
        {"discount_pct", type number}
    }, "en-US")
in
    Typed
```

```m
// stg_products
let
    Source = fnReadCsv("raw\products.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"list_price", type number}, {"standard_cost", type number}
    }, "en-US")
in
    Typed
```

```m
// stg_customers
let
    Source = fnReadCsv("raw\customers.csv")
in
    Source
```

```m
// stg_regions
let
    Source = fnReadCsv("raw\regions.csv")
in
    Source
```

```m
// stg_budget
let
    Source = fnReadCsv("raw\budget.csv"),
    Typed  = Table.TransformColumnTypes(Source, {
        {"budget_net_sales", type number}, {"budget_gross_margin", type number}
    }, "en-US")
in
    Typed
```

A blank `discount_pct` in the CSV comes through as an empty text value. When `Table.TransformColumnTypes` converts
it to a number, it becomes `null`, and step 4 replaces that with `0`.

A helper for "first letter upper, rest lower". The built-in `Text.Proper` would turn `E-COMMERCE` into
`E-Commerce`, which does not match the conformed value `E-commerce`. Name it `fnSentenceCase`:

```m
(value as nullable text) as nullable text =>
    if value = null then null
    else
        let t = Text.Trim(value)
        in  Text.Upper(Text.Start(t, 1)) & Text.Lower(Text.Middle(t, 1))
```

### 2. Dimensions

```m
// dim_region
let
    Source  = stg_regions,
    Trimmed = Table.TransformColumns(Source, {
        {"region_code", Text.Trim, type text}, {"territory", Text.Trim, type text},
        {"region", Text.Trim, type text}
    }),
    Deduped = Table.Distinct(Trimmed, {"region_code"}),
    Sorted  = Table.Sort(Deduped, {{"region_code", Order.Ascending}}),
    Keyed   = Table.AddIndexColumn(Sorted, "region_key", 1, 1, Int64.Type),
    Ordered = Table.ReorderColumns(Keyed, {"region_key", "region_code", "territory", "region"})
in
    Ordered
```

```m
// dim_product
let
    Source  = stg_products,
    Cleaned = Table.TransformColumns(Source, {
        {"product_code", Text.Trim, type text}, {"product_name", Text.Trim, type text},
        {"category", fnSentenceCase, type text},          // ' laptops ' -> 'Laptops'
        {"subcategory", Text.Trim, type text}, {"brand", Text.Trim, type text}
    }),
    Sorted  = Table.Sort(Cleaned, {{"product_code", Order.Ascending}}),
    Keyed   = Table.AddIndexColumn(Sorted, "product_key", 1, 1, Int64.Type),
    Typed   = Table.TransformColumnTypes(Keyed, {
        {"list_price", Currency.Type}, {"standard_cost", Currency.Type}
    }),
    Ordered = Table.ReorderColumns(Typed, {"product_key", "product_code", "product_name",
                                           "category", "subcategory", "brand",
                                           "list_price", "standard_cost"})
in
    Ordered
```

```m
// dim_customer
let
    Source  = stg_customers,
    Cleaned = Table.TransformColumns(Source, {
        {"customer_code", Text.Trim, type text}, {"customer_name", Text.Trim, type text},
        {"segment", fnSentenceCase, type text},           // 'E-COMMERCE ' -> 'E-commerce'
        {"region_code", Text.Trim, type text}
    }),
    // look up the region surrogate key
    Merged  = Table.NestedJoin(Cleaned, {"region_code"}, dim_region, {"region_code"},
                               "region", JoinKind.Inner),
    Expanded = Table.ExpandTableColumn(Merged, "region", {"region_key"}, {"home_region_key"}),
    Sorted  = Table.Sort(Expanded, {{"customer_code", Order.Ascending}}),
    Keyed   = Table.AddIndexColumn(Sorted, "customer_key", 1, 1, Int64.Type),
    Selected = Table.SelectColumns(Keyed, {"customer_key", "customer_code", "customer_name",
                                           "segment", "home_region_key"})
in
    Selected
```

### 3. dim_date: calendar generated in M

```m
// dim_date
let
    StartDate = #date(Date.Year(List.Min(stg_orders[order_date])), 1, 1),
    EndDate   = #date(Date.Year(List.Max(stg_orders[ship_date])), 12, 31),
    DayCount  = Duration.Days(EndDate - StartDate) + 1,
    Dates     = List.Dates(StartDate, DayCount, #duration(1, 0, 0, 0)),
    AsTable   = Table.FromList(Dates, Splitter.SplitByNothing(), type table [full_date = date]),

    AddKey       = Table.AddColumn(AsTable, "date_key",
                       each Date.Year([full_date]) * 10000 + Date.Month([full_date]) * 100
                            + Date.Day([full_date]), Int64.Type),
    AddYear      = Table.AddColumn(AddKey, "year", each Date.Year([full_date]), Int64.Type),
    AddQuarter   = Table.AddColumn(AddYear, "quarter", each Date.QuarterOfYear([full_date]), Int64.Type),
    AddQLabel    = Table.AddColumn(AddQuarter, "quarter_label", each "Q" & Text.From([quarter]), type text),
    AddMonth     = Table.AddColumn(AddQLabel, "month", each Date.Month([full_date]), Int64.Type),
    AddMonthName = Table.AddColumn(AddMonth, "month_name", each Date.MonthName([full_date], "en-US"), type text),
    AddMonthShort= Table.AddColumn(AddMonthName, "month_short", each Text.Start([month_name], 3), type text),
    AddYearMonth = Table.AddColumn(AddMonthShort, "year_month",
                       each Text.From([year]) & "-" & Text.PadStart(Text.From([month]), 2, "0"), type text),
    AddMonthStart= Table.AddColumn(AddYearMonth, "month_start_date", each Date.StartOfMonth([full_date]), type date),
    AddDom       = Table.AddColumn(AddMonthStart, "day_of_month", each Date.Day([full_date]), Int64.Type),
    AddDow       = Table.AddColumn(AddDom, "day_of_week",                      // ISO: Monday = 1
                       each Date.DayOfWeek([full_date], Day.Monday) + 1, Int64.Type),
    AddDayName   = Table.AddColumn(AddDow, "day_name", each Date.DayOfWeekName([full_date], "en-US"), type text),
    AddWeekend   = Table.AddColumn(AddDayName, "is_weekend", each [day_of_week] >= 6, type logical),
    AddFY        = Table.AddColumn(AddWeekend, "fiscal_year",                  // FY Apr..Mar, named by end year
                       each if [month] >= 4 then [year] + 1 else [year], Int64.Type),
    AddFQ        = Table.AddColumn(AddFY, "fiscal_quarter",
                       each Number.IntegerDivide(Number.Mod([month] + 8, 12), 3) + 1, Int64.Type),
    Ordered      = Table.ReorderColumns(AddFQ, {"date_key", "full_date"} &
                       List.RemoveItems(Table.ColumnNames(AddFQ), {"date_key", "full_date"}))
in
    Ordered
```

### 4. fact_sales

```m
// fact_sales
let
    Source   = stg_orders,
    Trimmed  = Table.TransformColumns(Source, {
        {"order_id", Text.Trim, type text}, {"customer_code", Text.Trim, type text},
        {"product_code", Text.Trim, type text}
    }),
    // duplicate lines re-sent by the source system: keep the first per natural key
    Deduped  = Table.Distinct(Trimmed, {"order_id", "order_line"}),
    // blank discount means no discount
    NoNulls  = Table.ReplaceValue(Deduped, null, 0, Replacer.ReplaceValue, {"discount_pct"}),

    // measures rounded to cents per line, half away from zero, to match SQL ROUND()
    // (M's default Number.Round rounds half to even)
    R2       = (x as number) as number => Number.Round(x, 2, RoundingMode.AwayFromZero),
    AddGross = Table.AddColumn(NoNulls, "gross_sales", each R2([quantity] * [unit_price]), type number),
    AddDisc  = Table.AddColumn(AddGross, "discount_amount",
                   each R2([quantity] * [unit_price] * [discount_pct]), type number),
    AddNet   = Table.AddColumn(AddDisc, "net_sales", each [gross_sales] - [discount_amount], type number),
    AddCogs  = Table.AddColumn(AddNet, "cogs", each R2([quantity] * [unit_cost]), type number),
    AddGM    = Table.AddColumn(AddCogs, "gross_margin", each [net_sales] - [cogs], type number),

    // integer yyyymmdd keys for the two date roles
    ToKey    = (d as date) as number => Date.Year(d) * 10000 + Date.Month(d) * 100 + Date.Day(d),
    AddDateKey = Table.AddColumn(AddGM, "date_key", each ToKey([order_date]), Int64.Type),
    AddShipKey = Table.AddColumn(AddDateKey, "ship_date_key", each ToKey([ship_date]), Int64.Type),

    // surrogate key lookups (inner joins: an unknown code drops the row, so compare row counts after a refresh)
    JoinProd   = Table.NestedJoin(AddShipKey, {"product_code"}, dim_product, {"product_code"}, "p", JoinKind.Inner),
    ExpProd    = Table.ExpandTableColumn(JoinProd, "p", {"product_key"}),
    JoinCust   = Table.NestedJoin(ExpProd, {"customer_code"}, dim_customer, {"customer_code"}, "c", JoinKind.Inner),
    ExpCust    = Table.ExpandTableColumn(JoinCust, "c", {"customer_key", "home_region_key"},
                                                       {"customer_key", "region_key"}),

    Selected = Table.SelectColumns(ExpCust, {
        "order_id", "order_line", "date_key", "ship_date_key", "product_key", "customer_key",
        "region_key", "quantity", "unit_price", "unit_cost", "discount_pct",
        "gross_sales", "discount_amount", "net_sales", "cogs", "gross_margin"}),
    Typed    = Table.TransformColumnTypes(Selected, {
        {"unit_price", Currency.Type}, {"unit_cost", Currency.Type},
        {"gross_sales", Currency.Type}, {"discount_amount", Currency.Type},
        {"net_sales", Currency.Type}, {"cogs", Currency.Type}, {"gross_margin", Currency.Type}
    })
in
    Typed
```

### 5. fact_budget

```m
// fact_budget
let
    Source  = stg_budget,
    Cleaned = Table.TransformColumns(Source, {
        {"region_code", Text.Trim, type text}, {"category", fnSentenceCase, type text}
    }),
    // 'YYYY-MM' -> first-of-month yyyymmdd key
    AddKey  = Table.AddColumn(Cleaned, "date_key",
                  each Number.From(Text.Replace([budget_month], "-", "") & "01"), Int64.Type),
    Joined  = Table.NestedJoin(AddKey, {"region_code"}, dim_region, {"region_code"}, "r", JoinKind.Inner),
    Expanded = Table.ExpandTableColumn(Joined, "r", {"region_key"}),
    Selected = Table.SelectColumns(Expanded, {"date_key", "region_key", "category",
                                              "budget_net_sales", "budget_gross_margin"}),
    Typed   = Table.TransformColumnTypes(Selected, {
        {"budget_net_sales", Currency.Type}, {"budget_gross_margin", Currency.Type}
    })
in
    Typed
```

---

## Checking that Option B matches the SQL build

After a refresh, compare these numbers with the SQL warehouse. Use a card visual, or run the queries against
`data/warehouse.db`:

| Check | Expected (seed 42) |
|---|---|
| `fact_sales` row count | 15,058 (15,118 raw lines minus 60 duplicates) |
| `fact_budget` row count | 1,152 |
| `dim_date` row count | 1,461 (2023-01-01 to 2026-12-31) |
| Distinct `dim_product[category]` | 4 |
| Distinct `dim_customer[segment]` | 3 |
| `[Total Sales]` for 2025 | matches `q01` 2025 total in `outputs/results/` |

**Query folding:** CSV sources do not fold, so every step runs in the Power Query engine. That is fine at this size.
Against a SQL source, do the trim, dedupe and joins in a view or in SQL (Option A) and keep M to typing and light
shaping, so the work folds back to the server.
