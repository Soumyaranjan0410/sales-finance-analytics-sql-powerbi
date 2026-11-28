/* q08 - How discount depth affects margin, by segment.
   Techniques: CASE banding inside a CTE, conditional aggregation (pivot-style)
   with SUM(CASE ...). T-SQL: same, or the PIVOT operator. */
WITH banded AS (
    SELECT c.segment,
           CASE WHEN f.discount_pct = 0     THEN '0%'
                WHEN f.discount_pct <= 0.05 THEN '1-5%'
                WHEN f.discount_pct <= 0.10 THEN '6-10%'
                WHEN f.discount_pct <= 0.15 THEN '11-15%'
                ELSE '16%+' END AS discount_band,
           CASE WHEN f.discount_pct = 0     THEN 1
                WHEN f.discount_pct <= 0.05 THEN 2
                WHEN f.discount_pct <= 0.10 THEN 3
                WHEN f.discount_pct <= 0.15 THEN 4
                ELSE 5 END AS band_order,
           f.net_sales, f.gross_margin
    FROM fact_sales   AS f
    JOIN dim_customer AS c ON c.customer_key = f.customer_key
)
SELECT discount_band,
       COUNT(*)                                                         AS order_lines,
       ROUND(SUM(net_sales), 2)                                         AS net_sales,
       ROUND(100.0 * SUM(gross_margin) / SUM(net_sales), 2)             AS gross_margin_pct,
       ROUND(SUM(CASE WHEN segment = 'Retail'     THEN net_sales ELSE 0 END), 2) AS retail_net_sales,
       ROUND(SUM(CASE WHEN segment = 'Wholesale'  THEN net_sales ELSE 0 END), 2) AS wholesale_net_sales,
       ROUND(SUM(CASE WHEN segment = 'E-commerce' THEN net_sales ELSE 0 END), 2) AS ecommerce_net_sales
FROM banded
GROUP BY discount_band, band_order
ORDER BY band_order;
