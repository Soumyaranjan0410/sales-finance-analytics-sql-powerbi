/* q05 - Top 3 products per category in the latest year (top-N per group),
         with share of category and rank movement vs the prior year.
   Techniques: ROW_NUMBER() for a strict top-N, RANK() for the prior-year rank,
               SUM() OVER (PARTITION BY) for share of category.
   T-SQL alternative: CROSS APPLY (SELECT TOP (3) ... ORDER BY ...) per category. */
WITH latest AS (
    SELECT MAX(d.year) AS year
    FROM fact_sales AS f JOIN dim_date AS d ON d.date_key = f.date_key
),
product_year AS (
    SELECT d.year, p.category, p.product_name,
           SUM(f.net_sales)    AS net_sales,
           SUM(f.gross_margin) AS gross_margin,
           SUM(f.quantity)     AS units
    FROM fact_sales  AS f
    JOIN dim_date    AS d ON d.date_key    = f.date_key
    JOIN dim_product AS p ON p.product_key = f.product_key
    WHERE d.year IN ((SELECT year FROM latest), (SELECT year FROM latest) - 1)
    GROUP BY d.year, p.category, p.product_name
),
ranked AS (
    SELECT py.*,
           ROW_NUMBER() OVER (PARTITION BY year, category ORDER BY net_sales DESC) AS rn,
           RANK()       OVER (PARTITION BY year, category ORDER BY net_sales DESC) AS sales_rank,
           100.0 * net_sales / SUM(net_sales) OVER (PARTITION BY year, category)  AS share_of_category
    FROM product_year AS py
)
SELECT cur.year,
       cur.category,
       cur.rn                                        AS rank_in_category,
       cur.product_name,
       cur.units,
       ROUND(cur.net_sales, 2)                       AS net_sales,
       ROUND(100.0 * cur.gross_margin / cur.net_sales, 2) AS gross_margin_pct,
       ROUND(cur.share_of_category, 2)               AS share_of_category_pct,
       prev.sales_rank                               AS prior_year_rank
FROM ranked AS cur
LEFT JOIN ranked AS prev
       ON prev.product_name = cur.product_name AND prev.year = cur.year - 1
WHERE cur.year = (SELECT year FROM latest)
  AND cur.rn <= 3
ORDER BY cur.category, cur.rn;
