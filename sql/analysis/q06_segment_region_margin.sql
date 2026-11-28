/* q06 - Segment x region profitability (all years): net sales, discount rate,
         gross margin %, share of company total and rank of regions within each segment.
   Techniques: SUM() OVER () for a grand total without a second query, DENSE_RANK(). */
WITH seg_region AS (
    SELECT c.segment,
           r.region,
           SUM(f.gross_sales)     AS gross_sales,
           SUM(f.discount_amount) AS discount_amount,
           SUM(f.net_sales)       AS net_sales,
           SUM(f.gross_margin)    AS gross_margin,
           COUNT(DISTINCT c.customer_key) AS customers
    FROM fact_sales   AS f
    JOIN dim_customer AS c ON c.customer_key = f.customer_key
    JOIN dim_region   AS r ON r.region_key   = f.region_key
    GROUP BY c.segment, r.region
)
SELECT segment,
       region,
       customers,
       ROUND(net_sales, 2)                                          AS net_sales,
       ROUND(100.0 * discount_amount / gross_sales, 2)              AS discount_rate_pct,
       ROUND(100.0 * gross_margin / net_sales, 2)                   AS gross_margin_pct,
       ROUND(100.0 * net_sales / SUM(net_sales) OVER (), 2)         AS share_of_total_pct,
       DENSE_RANK() OVER (PARTITION BY segment ORDER BY net_sales DESC) AS region_rank_in_segment
FROM seg_region
ORDER BY segment, region_rank_in_segment;
