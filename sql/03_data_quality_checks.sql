/* ============================================================================
   03_data_quality_checks.sql
   Every row is one check; failed_rows must be 0 for the load to be accepted.
   build_warehouse.py runs this and raises if any check fails.
   ============================================================================ */
SELECT 'fact_sales rows lost vs distinct staging lines' AS check_name,
       (SELECT COUNT(*) FROM (SELECT DISTINCT TRIM(order_id), order_line FROM stg_orders) AS s)
     - (SELECT COUNT(*) FROM fact_sales)                AS failed_rows
UNION ALL
SELECT 'fact_sales orphan date_key', COUNT(*)
FROM fact_sales f LEFT JOIN dim_date d ON d.date_key = f.date_key WHERE d.date_key IS NULL
UNION ALL
SELECT 'fact_sales orphan ship_date_key', COUNT(*)
FROM fact_sales f LEFT JOIN dim_date d ON d.date_key = f.ship_date_key WHERE d.date_key IS NULL
UNION ALL
SELECT 'fact_sales orphan product_key', COUNT(*)
FROM fact_sales f LEFT JOIN dim_product p ON p.product_key = f.product_key WHERE p.product_key IS NULL
UNION ALL
SELECT 'fact_sales orphan customer_key', COUNT(*)
FROM fact_sales f LEFT JOIN dim_customer c ON c.customer_key = f.customer_key WHERE c.customer_key IS NULL
UNION ALL
SELECT 'fact_sales orphan region_key', COUNT(*)
FROM fact_sales f LEFT JOIN dim_region r ON r.region_key = f.region_key WHERE r.region_key IS NULL
UNION ALL
SELECT 'fact_sales net_sales <> gross - discount', COUNT(*)
FROM fact_sales WHERE ABS(net_sales - (gross_sales - discount_amount)) > 0.005
UNION ALL
SELECT 'fact_sales gross_margin <> net - cogs', COUNT(*)
FROM fact_sales WHERE ABS(gross_margin - (net_sales - cogs)) > 0.005
UNION ALL
SELECT 'fact_sales non-positive quantity or price', COUNT(*)
FROM fact_sales WHERE quantity <= 0 OR unit_price <= 0
UNION ALL
SELECT 'fact_sales ship date before order date', COUNT(*)
FROM fact_sales WHERE ship_date_key < date_key
UNION ALL
SELECT 'fact_budget rows lost vs staging', (SELECT COUNT(*) FROM stg_budget) - (SELECT COUNT(*) FROM fact_budget)
UNION ALL
SELECT 'fact_budget orphan date_key', COUNT(*)
FROM fact_budget b LEFT JOIN dim_date d ON d.date_key = b.date_key WHERE d.date_key IS NULL
UNION ALL
SELECT 'fact_budget category not in dim_product', COUNT(*)
FROM fact_budget b WHERE b.category NOT IN (SELECT DISTINCT category FROM dim_product)
UNION ALL
SELECT 'dim_product non-standard category values', COUNT(*)
FROM dim_product WHERE category NOT IN ('Laptops', 'Monitors', 'Accessories', 'Networking')
UNION ALL
SELECT 'dim_customer non-standard segment values', COUNT(*)
FROM dim_customer WHERE segment NOT IN ('Retail', 'Wholesale', 'E-commerce')
UNION ALL
SELECT 'dim_date gaps in calendar',
       (SELECT CAST(JULIANDAY(MAX(full_date)) - JULIANDAY(MIN(full_date)) + 1 AS INTEGER) FROM dim_date)
     - (SELECT COUNT(*) FROM dim_date);
