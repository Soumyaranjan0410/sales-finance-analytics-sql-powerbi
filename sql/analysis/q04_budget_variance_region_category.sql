/* q04 - Latest full year: budget vs actual by region x category, ranked from
         worst to best variance within each region.
   Techniques: scalar sub-query for the latest year, CTEs, RANK() OVER (PARTITION BY ...). */
WITH latest AS (
    SELECT MAX(d.year) AS year
    FROM fact_sales AS f JOIN dim_date AS d ON d.date_key = f.date_key
),
actual AS (
    SELECT r.region, p.category, SUM(f.net_sales) AS actual_net_sales
    FROM fact_sales  AS f
    JOIN dim_date    AS d ON d.date_key    = f.date_key
    JOIN dim_region  AS r ON r.region_key  = f.region_key
    JOIN dim_product AS p ON p.product_key = f.product_key
    WHERE d.year = (SELECT year FROM latest)
    GROUP BY r.region, p.category
),
budget AS (
    SELECT r.region, b.category, SUM(b.budget_net_sales) AS budget_net_sales
    FROM fact_budget AS b
    JOIN dim_date    AS d ON d.date_key   = b.date_key
    JOIN dim_region  AS r ON r.region_key = b.region_key
    WHERE d.year = (SELECT year FROM latest)
    GROUP BY r.region, b.category
)
SELECT (SELECT year FROM latest)                                                AS year,
       b.region,
       b.category,
       ROUND(COALESCE(a.actual_net_sales, 0), 2)                                AS actual_net_sales,
       ROUND(b.budget_net_sales, 2)                                             AS budget_net_sales,
       ROUND(COALESCE(a.actual_net_sales, 0) - b.budget_net_sales, 2)           AS variance,
       ROUND(100.0 * (COALESCE(a.actual_net_sales, 0) - b.budget_net_sales)
                   / b.budget_net_sales, 2)                                     AS variance_pct,
       RANK() OVER (PARTITION BY b.region
                    ORDER BY COALESCE(a.actual_net_sales, 0) - b.budget_net_sales) AS worst_rank_in_region
FROM budget AS b
LEFT JOIN actual AS a ON a.region = b.region AND a.category = b.category
ORDER BY b.region, worst_rank_in_region;
