/* ============================================================================
   02_load_star_schema.sql
   Staging -> star schema. Cleans and conforms the raw extracts:
     * TRIM + consistent casing for category / segment values
     * blank discount_pct -> 0
     * duplicate order lines removed with ROW_NUMBER()
     * surrogate keys looked up from the dimensions
   Run after the stg_* tables have been loaded.
   ============================================================================ */

/* ---------------------------------------------------------------------------
   dim_date: calendar generated with a recursive CTE. Covers whole years from
   the first order date to the last ship date (Power BI time intelligence
   needs complete years).
   T-SQL: drop the RECURSIVE keyword, add OPTION (MAXRECURSION 0) at the end,
          use DATEADD(day, 1, d) and DATEPART()/DATENAME()/FORMAT() instead of
          SQLite's DATE(d, '+1 day') and strftime().
   --------------------------------------------------------------------------- */
WITH RECURSIVE
bounds AS (
    SELECT DATE(MIN(order_date), 'start of year')                    AS first_day,
           DATE(MAX(ship_date), 'start of year', '+1 year', '-1 day') AS last_day
    FROM stg_orders
),
calendar (d) AS (
    SELECT first_day FROM bounds
    UNION ALL
    SELECT DATE(d, '+1 day') FROM calendar, bounds WHERE d < bounds.last_day
),
parts AS (
    SELECT d,
           CAST(strftime('%Y', d) AS INTEGER)                   AS y,
           CAST(strftime('%m', d) AS INTEGER)                   AS m,
           CAST(strftime('%d', d) AS INTEGER)                   AS dom,
           (CAST(strftime('%w', d) AS INTEGER) + 6) % 7 + 1     AS dow   -- ISO weekday
    FROM calendar
)
INSERT INTO dim_date (
    date_key, full_date, year, quarter, quarter_label, month, month_name, month_short,
    year_month, month_start_date, day_of_month, day_of_week, day_name, is_weekend,
    fiscal_year, fiscal_quarter)
SELECT
    y * 10000 + m * 100 + dom,
    d,
    y,
    (m + 2) / 3,
    'Q' || ((m + 2) / 3),                                        -- T-SQL: 'Q' + CAST(... AS VARCHAR)
    m,
    CASE m WHEN 1 THEN 'January' WHEN 2 THEN 'February' WHEN 3 THEN 'March'
           WHEN 4 THEN 'April'   WHEN 5 THEN 'May'      WHEN 6 THEN 'June'
           WHEN 7 THEN 'July'    WHEN 8 THEN 'August'   WHEN 9 THEN 'September'
           WHEN 10 THEN 'October' WHEN 11 THEN 'November' ELSE 'December' END,
    CASE m WHEN 1 THEN 'Jan' WHEN 2 THEN 'Feb' WHEN 3 THEN 'Mar' WHEN 4 THEN 'Apr'
           WHEN 5 THEN 'May' WHEN 6 THEN 'Jun' WHEN 7 THEN 'Jul' WHEN 8 THEN 'Aug'
           WHEN 9 THEN 'Sep' WHEN 10 THEN 'Oct' WHEN 11 THEN 'Nov' ELSE 'Dec' END,
    strftime('%Y-%m', d),                                        -- T-SQL: FORMAT(d, 'yyyy-MM')
    DATE(d, 'start of month'),                                   -- T-SQL: DATEFROMPARTS(y, m, 1)
    dom,
    dow,
    CASE dow WHEN 1 THEN 'Monday' WHEN 2 THEN 'Tuesday' WHEN 3 THEN 'Wednesday'
             WHEN 4 THEN 'Thursday' WHEN 5 THEN 'Friday' WHEN 6 THEN 'Saturday'
             ELSE 'Sunday' END,
    CASE WHEN dow IN (6, 7) THEN 1 ELSE 0 END,
    CASE WHEN m >= 4 THEN y + 1 ELSE y END,                      -- FY Apr..Mar
    ((m + 8) % 12) / 3 + 1
FROM parts;

/* ---------------------------------------------------------------------------
   dim_region
   --------------------------------------------------------------------------- */
INSERT INTO dim_region (region_code, territory, region)
SELECT DISTINCT TRIM(region_code), TRIM(territory), TRIM(region)
FROM stg_regions
ORDER BY 1;

/* ---------------------------------------------------------------------------
   dim_product: categories arrive with stray spaces / mixed case.
   "Proper case" for single-word values:
   SQLite: UPPER(SUBSTR(x,1,1)) || LOWER(SUBSTR(x,2))
   T-SQL : UPPER(LEFT(x,1)) + LOWER(SUBSTRING(x,2,LEN(x)))
   --------------------------------------------------------------------------- */
INSERT INTO dim_product (product_code, product_name, category, subcategory, brand,
                         list_price, standard_cost)
SELECT TRIM(product_code),
       TRIM(product_name),
       UPPER(SUBSTR(TRIM(category), 1, 1)) || LOWER(SUBSTR(TRIM(category), 2)),
       TRIM(subcategory),
       TRIM(brand),
       list_price,
       standard_cost
FROM stg_products
ORDER BY 1;

/* ---------------------------------------------------------------------------
   dim_customer: segment arrives as e.g. 'E-COMMERCE ' for some rows.
   --------------------------------------------------------------------------- */
INSERT INTO dim_customer (customer_code, customer_name, segment, home_region_key)
SELECT TRIM(c.customer_code),
       TRIM(c.customer_name),
       UPPER(SUBSTR(TRIM(c.segment), 1, 1)) || LOWER(SUBSTR(TRIM(c.segment), 2)),
       r.region_key
FROM stg_customers AS c
JOIN dim_region    AS r ON r.region_code = TRIM(c.region_code)
ORDER BY 1;

/* ---------------------------------------------------------------------------
   fact_sales: de-duplicate on the natural key (order_id, order_line), then
   derive the measures. Amounts are rounded to cents per line so that
   net_sales = gross_sales - discount_amount and
   gross_margin = net_sales - cogs hold exactly.
   T-SQL: identical ROW_NUMBER() syntax; CAST(REPLACE(d,'-','') AS INT) or
          CONVERT(INT, FORMAT(d,'yyyyMMdd')) for the date keys.
   --------------------------------------------------------------------------- */
WITH dedup AS (
    SELECT o.*,
           ROW_NUMBER() OVER (PARTITION BY TRIM(o.order_id), o.order_line
                              ORDER BY o.order_date) AS rn
    FROM stg_orders AS o
),
clean AS (
    SELECT TRIM(order_id)                                  AS order_id,
           order_line,
           CAST(REPLACE(order_date, '-', '') AS INTEGER)  AS date_key,
           CAST(REPLACE(ship_date, '-', '') AS INTEGER)   AS ship_date_key,
           TRIM(customer_code)                             AS customer_code,
           TRIM(product_code)                              AS product_code,
           quantity,
           unit_price,
           unit_cost,
           COALESCE(discount_pct, 0)                       AS discount_pct,
           ROUND(quantity * unit_price, 2)                                AS gross_sales,
           ROUND(quantity * unit_price * COALESCE(discount_pct, 0), 2)    AS discount_amount,
           ROUND(quantity * unit_cost, 2)                                 AS cogs
    FROM dedup
    WHERE rn = 1
)
INSERT INTO fact_sales (
    order_id, order_line, date_key, ship_date_key, product_key, customer_key, region_key,
    quantity, unit_price, unit_cost, discount_pct,
    gross_sales, discount_amount, net_sales, cogs, gross_margin)
SELECT c.order_id,
       c.order_line,
       c.date_key,
       c.ship_date_key,
       p.product_key,
       cu.customer_key,
       cu.home_region_key,
       c.quantity,
       c.unit_price,
       c.unit_cost,
       c.discount_pct,
       c.gross_sales,
       c.discount_amount,
       ROUND(c.gross_sales - c.discount_amount, 2),
       c.cogs,
       ROUND(c.gross_sales - c.discount_amount - c.cogs, 2)
FROM clean            AS c
JOIN dim_product      AS p  ON p.product_code   = c.product_code
JOIN dim_customer     AS cu ON cu.customer_code = c.customer_code
ORDER BY c.order_id, c.order_line;

/* ---------------------------------------------------------------------------
   fact_budget: month 'YYYY-MM' -> first-of-month date_key.
   T-SQL: CAST(REPLACE(budget_month, '-', '') + '01' AS INT)
   --------------------------------------------------------------------------- */
INSERT INTO fact_budget (date_key, region_key, category, budget_net_sales, budget_gross_margin)
SELECT CAST(REPLACE(b.budget_month, '-', '') || '01' AS INTEGER),
       r.region_key,
       UPPER(SUBSTR(TRIM(b.category), 1, 1)) || LOWER(SUBSTR(TRIM(b.category), 2)),
       b.budget_net_sales,
       b.budget_gross_margin
FROM stg_budget  AS b
JOIN dim_region  AS r ON r.region_code = TRIM(b.region_code)
ORDER BY 1, 2, 3;
