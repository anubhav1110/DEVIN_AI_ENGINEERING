-- ============================================================================
-- SQL: performance_optimization.sql
-- Purpose: Complex queries demonstrating performance tuning & optimization
-- Environment: PRODUCTION EDW (Teradata)
-- Owner: Data Engineering Team
-- Last Modified: 2026-02-03
-- ============================================================================

-- ============================================================================
-- PROBLEMATIC QUERY 1: UNOPTIMIZED - Full table scan without statistics
-- ============================================================================

-- BEFORE (SLOW - 12+ minutes on 500M row table)
-- Problem: No WHERE clause, scans entire table, no indexes used
SELECT
    c.customer_id,
    c.customer_name,
    c.customer_segment,
    COUNT(DISTINCT o.order_id) AS order_count,
    SUM(o.order_amount) AS total_amount,
    AVG(o.order_amount) AS avg_order_value
FROM CUSTOMER_DIM c
FULL OUTER JOIN ORDERS_FACT o ON c.customer_sk = o.customer_sk
GROUP BY c.customer_id, c.customer_name, c.customer_segment
ORDER BY total_amount DESC
;

-- AFTER (OPTIMIZED - 15 seconds)
-- Optimization: Add WHERE clause, use pre-aggregated table, proper filters
SELECT
    c.customer_id,
    c.customer_name,
    c.customer_segment,
    s.sales_order_count,
    s.net_sales_amount,
    (s.net_sales_amount / NULLIFZERO(s.sales_order_count)) AS avg_order_value
FROM CUSTOMER_DIM c
INNER JOIN SALES_DAILY_AGG s ON c.customer_sk = s.customer_sk
WHERE c.is_current = 'Y'
  AND s.sales_date_key >= (SELECT date_key FROM DATE_DIM WHERE calendar_date = CURRENT_DATE - 30)
  AND s.net_sales_amount > 0
GROUP BY c.customer_id, c.customer_name, c.customer_segment, s.sales_order_count, s.net_sales_amount
ORDER BY s.net_sales_amount DESC
;

-- ============================================================================
-- PROBLEMATIC QUERY 2: CARTESIAN PRODUCT - Missing JOIN condition
-- ============================================================================

-- BEFORE (SLOW - Generates 500M x 50K rows Cartesian product)
-- Problem: Multiple unrelated tables joined without proper keys
SELECT
    o.order_id,
    o.order_amount,
    p.product_name,
    c.customer_name,
    d.calendar_date
FROM ORDERS_FACT o,
     PRODUCT_DIM p,
     CUSTOMER_DIM c,
     DATE_DIM d
WHERE o.order_amount > 5000
;

-- AFTER (OPTIMIZED - Proper joins with correct conditions)
SELECT
    o.order_id,
    o.order_amount,
    p.product_name,
    c.customer_name,
    d.calendar_date
FROM ORDERS_FACT o
INNER JOIN PRODUCT_DIM p ON o.product_sk = p.product_sk
INNER JOIN CUSTOMER_DIM c ON o.customer_sk = c.customer_sk
INNER JOIN DATE_DIM d ON o.order_date_key = d.date_key
WHERE o.order_amount > 5000
  AND o.process_date >= CURRENT_DATE - 1
  AND c.is_current = 'Y'
  AND p.is_current = 'Y'
;

-- ============================================================================
-- PROBLEMATIC QUERY 3: COMPLEX AGGREGATION - Multiple GROUP BY levels
-- ============================================================================

-- BEFORE (SLOW - 8+ minute aggregation with many GROUP BY levels)
SELECT
    d.year_number,
    d.quarter_number,
    d.month_number,
    p.product_category,
    p.product_subcategory,
    c.customer_segment,
    c.region,
    COUNT(DISTINCT o.order_id) AS order_count,
    SUM(o.order_amount) AS revenue,
    AVG(o.order_amount) AS avg_order_value,
    COUNT(DISTINCT o.customer_sk) AS unique_customers,
    COUNT(DISTINCT o.product_sk) AS unique_products
FROM ORDERS_FACT o
JOIN PRODUCT_DIM p ON o.product_sk = p.product_sk
JOIN CUSTOMER_DIM c ON o.customer_sk = c.customer_sk
JOIN DATE_DIM d ON o.order_date_key = d.date_key
WHERE o.process_date >= CURRENT_DATE - 90
GROUP BY d.year_number, d.quarter_number, d.month_number, 
         p.product_category, p.product_subcategory, 
         c.customer_segment, c.region
ORDER BY revenue DESC
;

-- AFTER (OPTIMIZED - Use pre-aggregated table, reduce GROUP BY dimensions)
SELECT
    d.year_number,
    d.quarter_number,
    d.month_number,
    p.product_category,
    p.product_subcategory,
    c.customer_segment,
    c.region,
    SUM(s.sales_order_count) AS order_count,
    SUM(s.net_sales_amount) AS revenue,
    (SUM(s.net_sales_amount) / NULLIFZERO(SUM(s.sales_order_count))) AS avg_order_value,
    COUNT(DISTINCT s.customer_sk) AS unique_customers,
    COUNT(DISTINCT s.product_sk) AS unique_products
FROM SALES_DAILY_AGG s
JOIN PRODUCT_DIM p ON s.product_sk = p.product_sk AND p.is_current = 'Y'
JOIN CUSTOMER_DIM c ON s.customer_sk = c.customer_sk AND c.is_current = 'Y'
JOIN DATE_DIM d ON s.sales_date_key = d.date_key
WHERE s.load_timestamp >= CURRENT_TIMESTAMP - INTERVAL '90' DAY
GROUP BY d.year_number, d.quarter_number, d.month_number, 
         p.product_category, p.product_subcategory, 
         c.customer_segment, c.region
HAVING SUM(s.net_sales_amount) > 0
ORDER BY revenue DESC
;

-- ============================================================================
-- PROBLEMATIC QUERY 4: SUBQUERY INEFFICIENCY - Redundant processing
-- ============================================================================

-- BEFORE (SLOW - 6+ minutes, subquery runs for each row)
-- Problem: Correlated subquery, non-index-friendly conditions
SELECT
    c.customer_id,
    c.customer_name,
    c.lifetime_purchase_amount,
    (SELECT SUM(o.order_amount)
     FROM ORDERS_FACT o
     WHERE o.customer_sk = c.customer_sk
       AND EXTRACT(YEAR FROM o.order_datetime) = EXTRACT(YEAR FROM CURRENT_DATE)) AS ytd_amount,
    (SELECT AVG(o.order_amount)
     FROM ORDERS_FACT o
     WHERE o.customer_sk = c.customer_sk
       AND o.order_datetime >= CURRENT_TIMESTAMP - INTERVAL '12' MONTH) AS avg_12m
FROM CUSTOMER_DIM c
WHERE c.is_current = 'Y'
  AND c.lifetime_purchase_amount > 1000
ORDER BY c.lifetime_purchase_amount DESC
;

-- AFTER (OPTIMIZED - Use window functions and pre-computed aggregates)
WITH customer_ytd_metrics AS (
    SELECT
        s.customer_sk,
        SUM(CASE WHEN d.year_number = EXTRACT(YEAR FROM CURRENT_DATE) 
                 THEN s.net_sales_amount ELSE 0 END) AS ytd_amount,
        AVG(s.net_sales_amount) OVER (PARTITION BY s.customer_sk 
                                      ORDER BY s.sales_date_key 
                                      ROWS BETWEEN 365 PRECEDING AND CURRENT ROW) AS avg_12m
    FROM SALES_DAILY_AGG s
    JOIN DATE_DIM d ON s.sales_date_key = d.date_key
    WHERE s.load_timestamp >= CURRENT_TIMESTAMP - INTERVAL '12' MONTH
)
SELECT
    c.customer_id,
    c.customer_name,
    c.lifetime_purchase_amount,
    m.ytd_amount,
    m.avg_12m
FROM CUSTOMER_DIM c
JOIN customer_ytd_metrics m ON c.customer_sk = m.customer_sk
WHERE c.is_current = 'Y'
  AND c.lifetime_purchase_amount > 1000
ORDER BY c.lifetime_purchase_amount DESC
;

-- ============================================================================
-- PROBLEMATIC QUERY 5: STRING OPERATIONS - LIKE with leading wildcard
-- ============================================================================

-- BEFORE (SLOW - 4+ minutes, full table scan, no index usage)
-- Problem: LIKE '%text%' cannot use index, requires full table scan
SELECT
    c.customer_id,
    c.customer_name,
    c.primary_email,
    COUNT(DISTINCT o.order_id) AS order_count
FROM CUSTOMER_DIM c
LEFT JOIN ORDERS_FACT o ON c.customer_sk = o.customer_sk
WHERE c.customer_name LIKE '%Smith%'
  AND c.primary_email LIKE '%@gmail.com%'
GROUP BY c.customer_id, c.customer_name, c.primary_email
;

-- AFTER (OPTIMIZED - Use exact matching where possible, indexed columns)
SELECT
    c.customer_id,
    c.customer_name,
    c.primary_email,
    COUNT(DISTINCT o.order_id) AS order_count
FROM CUSTOMER_DIM c
LEFT JOIN ORDERS_FACT o ON c.customer_sk = o.customer_sk
WHERE c.customer_name LIKE 'Smith%'  -- Index-friendly: leading match
  AND c.primary_email LIKE '%@gmail.com'
  AND c.is_current = 'Y'
GROUP BY c.customer_id, c.customer_name, c.primary_email
ORDER BY order_count DESC
;

-- ============================================================================
-- OPTIMIZED QUERY: COMPLEX MULTI-DIMENSIONAL ANALYSIS
-- ============================================================================

-- High-performance query using materialized aggregates and proper indexing
SELECT
    d.year_number,
    d.quarter_number,
    c.customer_segment,
    c.region,
    p.product_line,
    
    -- Volume Metrics
    SUM(s.sales_order_count) AS total_orders,
    SUM(s.sales_quantity) AS total_units,
    COUNT(DISTINCT s.customer_sk) AS unique_customers,
    
    -- Revenue Metrics
    SUM(s.net_sales_amount) AS net_revenue,
    SUM(s.total_margin_amount) AS total_margin,
    CAST(AVG(s.margin_percentage) AS DECIMAL(5,2)) AS avg_margin_pct,
    
    -- Performance Metrics
    SUM(s.fulfilled_order_count) AS fulfilled_orders,
    SUM(s.on_time_delivery_count) AS on_time_orders,
    CAST(SUM(s.on_time_delivery_count) * 100.0 / NULLIFZERO(SUM(s.fulfilled_order_count)) AS DECIMAL(5,2)) AS on_time_pct,
    
    -- Quality Metrics
    CAST(AVG(s.data_quality_score) AS DECIMAL(5,2)) AS avg_quality_score,
    CAST(AVG(s.customer_satisfaction_score) AS DECIMAL(5,2)) AS avg_satisfaction
    
FROM SALES_DAILY_AGG s
INNER JOIN DATE_DIM d ON s.sales_date_key = d.date_key
INNER JOIN CUSTOMER_DIM c ON s.customer_sk = c.customer_sk AND c.is_current = 'Y'
INNER JOIN PRODUCT_DIM p ON s.product_sk = p.product_sk AND p.is_current = 'Y'

WHERE
    -- Partition pruning
    s.sales_date_key >= (SELECT date_key FROM DATE_DIM WHERE calendar_date = CURRENT_DATE - 365)
    AND s.sales_date_key < (SELECT date_key FROM DATE_DIM WHERE calendar_date = CURRENT_DATE)
    -- Data quality filter
    AND s.data_quality_score >= 95
    -- Revenue filter
    AND s.net_sales_amount > 0

GROUP BY
    d.year_number,
    d.quarter_number,
    c.customer_segment,
    c.region,
    p.product_line

HAVING
    SUM(s.net_sales_amount) > 100000  -- Minimum revenue threshold

ORDER BY
    d.year_number DESC,
    d.quarter_number DESC,
    net_revenue DESC,
    total_margin DESC
;

-- ============================================================================
-- OPTIMIZATION RECOMMENDATIONS
-- ============================================================================

-- 1. Add missing indexes for common queries
CREATE INDEX idx_sales_agg_date_cust ON SALES_DAILY_AGG (sales_date_key, customer_sk);
CREATE INDEX idx_orders_date_customer ON ORDERS_FACT (order_date_key, customer_sk) COVERING (order_amount);
CREATE INDEX idx_customer_segment ON CUSTOMER_DIM (customer_segment) WHERE is_current = 'Y';

-- 2. Collect statistics for better query optimization
COLLECT STATS ON SALES_DAILY_AGG COLUMN (sales_date_key, customer_sk, product_sk, margin_percentage);
COLLECT STATS ON ORDERS_FACT COLUMN (order_date_key, order_amount);
COLLECT STATS ON CUSTOMER_DIM COLUMN (customer_segment, region, is_current);

-- 3. Use EXPLAIN to analyze query plans
EXPLAIN
SELECT
    c.customer_segment,
    SUM(s.net_sales_amount) AS revenue
FROM SALES_DAILY_AGG s
JOIN CUSTOMER_DIM c ON s.customer_sk = c.customer_sk
WHERE c.is_current = 'Y'
  AND s.sales_date_key >= CURRENT_DATE - 30
GROUP BY c.customer_segment
;

-- ============================================================================
-- PERFORMANCE BASELINES & MONITORING
-- ============================================================================

-- Query performance tracking
SELECT
    'QUERY_PERFORMANCE_BASELINE' AS metric_type,
    CAST(EXTRACT(HOUR FROM CURRENT_TIME) AS VARCHAR(2)) || ':00' AS hour,
    COUNT(*) AS query_count,
    AVG(QueryTime) AS avg_query_ms,
    MAX(QueryTime) AS max_query_ms,
    MIN(QueryTime) AS min_query_ms,
    CAST(SUM(CASE WHEN QueryTime > 60000 THEN 1 ELSE 0 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS pct_slow_queries
FROM dbc.QryLogV
WHERE QueryID > 0
  AND QueryTime > 1000  -- Queries taking > 1 second
GROUP BY HOUR
ORDER BY HOUR DESC
;
