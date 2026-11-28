/* q01 - Monthly net sales with YTD running total, cumulative total,
         3-month moving average and same-month-last-year (YoY).
   Techniques: CTE, SUM() OVER (PARTITION BY ... ORDER BY ... ROWS ...), AVG() OVER, LAG().
   T-SQL: identical window syntax (SQL Server 2012+). */
WITH monthly AS (
    SELECT d.year,
           d.month,
           d.year_month,
           SUM(f.net_sales)           AS net_sales,
           SUM(f.gross_margin)        AS gross_margin,
           COUNT(DISTINCT f.order_id) AS orders
    FROM fact_sales AS f
    JOIN dim_date   AS d ON d.date_key = f.date_key
    GROUP BY d.year, d.month, d.year_month
),
windowed AS (
    SELECT m.*,
           SUM(net_sales) OVER (PARTITION BY year ORDER BY month
                                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS ytd_net_sales,
           SUM(net_sales) OVER (ORDER BY year, month
                                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_net_sales,
           AVG(net_sales) OVER (ORDER BY year, month
                                ROWS BETWEEN 2 PRECEDING AND CURRENT ROW)         AS moving_avg_3m,
           -- all 12 months exist every year, so the row 12 back is the same month last year
           LAG(net_sales, 12) OVER (ORDER BY year, month)                         AS net_sales_py
    FROM monthly AS m
)
SELECT year,
       month,
       year_month,
       orders,
       ROUND(net_sales, 2)                                       AS net_sales,
       ROUND(100.0 * gross_margin / net_sales, 2)                AS gross_margin_pct,
       ROUND(ytd_net_sales, 2)                                   AS ytd_net_sales,
       ROUND(cumulative_net_sales, 2)                            AS cumulative_net_sales,
       ROUND(moving_avg_3m, 2)                                   AS moving_avg_3m,
       ROUND(net_sales_py, 2)                                    AS net_sales_py,
       ROUND(100.0 * (net_sales - net_sales_py) / net_sales_py, 2) AS yoy_pct
FROM windowed
ORDER BY year, month;
