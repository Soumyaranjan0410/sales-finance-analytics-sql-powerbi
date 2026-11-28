/* q02 - Annual net sales, gross margin % and YoY growth per product category.
   Techniques: CTE, LAG() OVER (PARTITION BY ...), share of year via SUM() OVER (PARTITION BY year). */
WITH annual AS (
    SELECT d.year,
           p.category,
           SUM(f.net_sales)    AS net_sales,
           SUM(f.gross_margin) AS gross_margin,
           SUM(f.quantity)     AS units
    FROM fact_sales  AS f
    JOIN dim_date    AS d ON d.date_key    = f.date_key
    JOIN dim_product AS p ON p.product_key = f.product_key
    GROUP BY d.year, p.category
)
SELECT year,
       category,
       units,
       ROUND(net_sales, 2)                                                      AS net_sales,
       ROUND(100.0 * gross_margin / net_sales, 2)                               AS gross_margin_pct,
       ROUND(100.0 * net_sales / SUM(net_sales) OVER (PARTITION BY year), 2)    AS share_of_year_pct,
       ROUND(LAG(net_sales) OVER (PARTITION BY category ORDER BY year), 2)      AS net_sales_py,
       ROUND(100.0 * (net_sales - LAG(net_sales) OVER (PARTITION BY category ORDER BY year))
                   / LAG(net_sales) OVER (PARTITION BY category ORDER BY year), 2) AS yoy_pct
FROM annual
ORDER BY category, year;
