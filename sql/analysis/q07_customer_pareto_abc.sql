/* q07 - Customer Pareto / ABC classification for the latest year.
         A = customers making up the first 80% of net sales, B = next 15%, C = rest.
   Techniques: running SUM() OVER (ORDER BY ... DESC), share via SUM() OVER (),
               CASE on a window result, NTILE() deciles. */
WITH latest AS (
    SELECT MAX(d.year) AS year
    FROM fact_sales AS f JOIN dim_date AS d ON d.date_key = f.date_key
),
cust AS (
    SELECT c.customer_code, c.customer_name, c.segment,
           SUM(f.net_sales)           AS net_sales,
           COUNT(DISTINCT f.order_id) AS orders
    FROM fact_sales   AS f
    JOIN dim_customer AS c ON c.customer_key = f.customer_key
    JOIN dim_date     AS d ON d.date_key     = f.date_key
    WHERE d.year = (SELECT year FROM latest)
    GROUP BY c.customer_code, c.customer_name, c.segment
),
running AS (
    SELECT cust.*,
           ROW_NUMBER() OVER (ORDER BY net_sales DESC, customer_code)               AS sales_rank,
           SUM(net_sales) OVER (ORDER BY net_sales DESC, customer_code
                                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)   AS running_sales,
           SUM(net_sales) OVER ()                                                    AS total_sales,
           COUNT(*) OVER ()                                                          AS n_customers,
           NTILE(10) OVER (ORDER BY net_sales DESC, customer_code)                  AS sales_decile
    FROM cust
)
SELECT sales_rank,
       customer_code,
       customer_name,
       segment,
       orders,
       ROUND(net_sales, 2)                                        AS net_sales,
       ROUND(100.0 * net_sales / total_sales, 3)                  AS share_pct,
       ROUND(100.0 * running_sales / total_sales, 2)              AS cumulative_share_pct,
       ROUND(100.0 * sales_rank / n_customers, 2)                 AS customer_percentile,
       sales_decile,
       CASE WHEN running_sales - net_sales < 0.80 * total_sales THEN 'A'
            WHEN running_sales - net_sales < 0.95 * total_sales THEN 'B'
            ELSE 'C' END                                          AS abc_class
FROM running
ORDER BY sales_rank;
