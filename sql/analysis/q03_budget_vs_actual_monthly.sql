/* q03 - Budget vs actual by month and region, with variance, variance % and
         YTD cumulative variance.
   Techniques: two aggregated CTEs at the same grain joined together (avoids the
   fan-out you get from joining the two fact tables directly), windowed YTD sum.
   T-SQL: identical. */
WITH actual AS (
    SELECT d.year, d.month, r.region,
           SUM(f.net_sales)    AS actual_net_sales,
           SUM(f.gross_margin) AS actual_gross_margin
    FROM fact_sales AS f
    JOIN dim_date   AS d ON d.date_key   = f.date_key
    JOIN dim_region AS r ON r.region_key = f.region_key
    GROUP BY d.year, d.month, r.region
),
budget AS (
    SELECT d.year, d.month, r.region,
           SUM(b.budget_net_sales)    AS budget_net_sales,
           SUM(b.budget_gross_margin) AS budget_gross_margin
    FROM fact_budget AS b
    JOIN dim_date    AS d ON d.date_key   = b.date_key
    JOIN dim_region  AS r ON r.region_key = b.region_key
    GROUP BY d.year, d.month, r.region
),
joined AS (
    SELECT b.year, b.month, b.region,
           COALESCE(a.actual_net_sales, 0)    AS actual_net_sales,
           b.budget_net_sales,
           COALESCE(a.actual_gross_margin, 0) AS actual_gross_margin,
           b.budget_gross_margin
    FROM budget AS b
    LEFT JOIN actual AS a
           ON a.year = b.year AND a.month = b.month AND a.region = b.region
)
SELECT year,
       month,
       region,
       ROUND(actual_net_sales, 2)                                              AS actual_net_sales,
       ROUND(budget_net_sales, 2)                                              AS budget_net_sales,
       ROUND(actual_net_sales - budget_net_sales, 2)                           AS variance,
       ROUND(100.0 * (actual_net_sales - budget_net_sales) / budget_net_sales, 2) AS variance_pct,
       ROUND(SUM(actual_net_sales - budget_net_sales)
                 OVER (PARTITION BY year, region ORDER BY month
                       ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2)  AS ytd_variance,
       ROUND(actual_gross_margin - budget_gross_margin, 2)                     AS gross_margin_variance
FROM joined
ORDER BY year, region, month;
