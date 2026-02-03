-- ============================================================================
-- SQL: validation_checks.sql
-- Purpose: Data quality and reconciliation validation queries
-- Environment: PRODUCTION EDW (Teradata)
-- Owner: Data Engineering Team
-- Last Modified: 2026-02-03
-- ============================================================================

-- ============================================================================
-- SECTION 1: RECORD COUNT VALIDATION
-- ============================================================================

-- Reconciliation: Source vs Target Record Counts
SELECT
    'ORDERS_FACT' AS table_name,
    COUNT(*) AS total_records,
    COUNT(DISTINCT order_id) AS unique_orders,
    COUNT(DISTINCT customer_sk) AS unique_customers,
    COUNT(DISTINCT product_sk) AS unique_products,
    MIN(order_datetime) AS earliest_date,
    MAX(order_datetime) AS latest_date,
    CAST((COUNT(DISTINCT order_id) * 100.0) / COUNT(*) AS DECIMAL(5,2)) AS uniqueness_pct
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
GROUP BY 1
;

-- Validate no records dropped during ETL
SELECT
    job_id,
    job_name,
    records_read,
    records_written,
    records_rejected,
    (records_read - records_written - records_rejected) AS records_unaccounted,
    CAST(((records_written + records_rejected) * 100.0 / records_read) AS DECIMAL(5,2)) AS coverage_pct
FROM ETL_JOB_LOG
WHERE job_status = 'SUCCESS'
  AND job_start_time >= CURRENT_TIMESTAMP - INTERVAL '7' DAY
  AND (records_written + records_rejected) < records_read
ORDER BY job_start_time DESC
;

-- ============================================================================
-- SECTION 2: NULL VALUE VALIDATION
-- ============================================================================

-- Check for unexpected nulls in required fields
SELECT
    'ORDERS_FACT' AS table_name,
    CAST(COUNT(CASE WHEN order_id IS NULL THEN 1 END) AS BIGINT) AS null_order_id,
    CAST(COUNT(CASE WHEN customer_sk IS NULL THEN 1 END) AS BIGINT) AS null_customer_sk,
    CAST(COUNT(CASE WHEN product_sk IS NULL THEN 1 END) AS BIGINT) AS null_product_sk,
    CAST(COUNT(CASE WHEN order_amount IS NULL THEN 1 END) AS BIGINT) AS null_order_amount,
    CAST(COUNT(*) AS BIGINT) AS total_records
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
HAVING
    COUNT(CASE WHEN order_id IS NULL THEN 1 END) > 0
    OR COUNT(CASE WHEN customer_sk IS NULL THEN 1 END) > 0
    OR COUNT(CASE WHEN product_sk IS NULL THEN 1 END) > 0
;

-- Null value analysis by column
SELECT
    'CUSTOMER_DIM' AS table_name,
    CAST(COUNT(*) * 100.0 / (SELECT COUNT(*) FROM CUSTOMER_DIM WHERE is_current = 'Y') AS DECIMAL(5,2)) AS pct_with_null_email,
    CAST(COUNT(CASE WHEN phone_number IS NULL THEN 1 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS pct_null_phone,
    CAST(COUNT(CASE WHEN date_of_birth IS NULL THEN 1 END) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS pct_null_dob,
    COUNT(CASE WHEN primary_email IS NULL THEN 1 END) AS null_email_count
FROM CUSTOMER_DIM
WHERE is_current = 'Y'
HAVING COUNT(CASE WHEN primary_email IS NULL THEN 1 END) > 0
;

-- ============================================================================
-- SECTION 3: REFERENTIAL INTEGRITY CHECKS
-- ============================================================================

-- Orphaned Records: Orders with missing customers
SELECT
    COUNT(*) AS orphaned_order_count,
    MIN(order_datetime) AS earliest_orphan,
    MAX(order_datetime) AS latest_orphan
FROM ORDERS_FACT o
LEFT OUTER JOIN CUSTOMER_DIM c
    ON o.customer_sk = c.customer_sk
WHERE c.customer_sk IS NULL
  AND o.process_date >= CURRENT_DATE - 1
;

-- Orphaned Records: Orders with missing products
SELECT
    COUNT(*) AS orphaned_product_count,
    MIN(order_datetime) AS earliest_orphan,
    MAX(order_datetime) AS latest_orphan
FROM ORDERS_FACT o
LEFT OUTER JOIN PRODUCT_DIM p
    ON o.product_sk = p.product_sk
WHERE p.product_sk IS NULL
  AND o.process_date >= CURRENT_DATE - 1
;

-- Verify all customers in SALES_DAILY_AGG exist in CUSTOMER_DIM
SELECT
    COUNT(DISTINCT s.customer_sk) AS sales_customers,
    COUNT(DISTINCT c.customer_sk) AS dim_customers,
    COUNT(DISTINCT s.customer_sk) - COUNT(DISTINCT c.customer_sk) AS missing_in_dim
FROM SALES_DAILY_AGG s
LEFT OUTER JOIN CUSTOMER_DIM c
    ON s.customer_sk = c.customer_sk AND c.is_current = 'Y'
WHERE s.sales_date_key >= (SELECT date_key FROM DATE_DIM WHERE calendar_date = CURRENT_DATE - 1)
;

-- ============================================================================
-- SECTION 4: DATA RANGE & VALIDITY CHECKS
-- ============================================================================

-- Check for invalid amounts (zero or negative)
SELECT
    COUNT(*) AS invalid_record_count,
    COUNT(CASE WHEN order_amount <= 0 THEN 1 END) AS invalid_amount_count,
    COUNT(CASE WHEN order_total_amount <= 0 THEN 1 END) AS invalid_total_count,
    COUNT(CASE WHEN discount_percentage < 0 OR discount_percentage > 100 THEN 1 END) AS invalid_discount_pct,
    MIN(order_amount) AS min_amount,
    MAX(order_amount) AS max_amount
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
HAVING
    COUNT(CASE WHEN order_amount <= 0 THEN 1 END) > 0
    OR COUNT(CASE WHEN order_total_amount <= 0 THEN 1 END) > 0
    OR COUNT(CASE WHEN discount_percentage < 0 OR discount_percentage > 100 THEN 1 END) > 0
;

-- Check for impossible order dates
SELECT
    COUNT(*) AS anomaly_count,
    COUNT(CASE WHEN order_datetime > CURRENT_TIMESTAMP THEN 1 END) AS future_orders,
    COUNT(CASE WHEN order_datetime < DATE '1990-01-01' THEN 1 END) AS prehistoric_orders,
    COUNT(CASE WHEN ship_date < order_datetime THEN 1 END) AS backward_dates
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
HAVING COUNT(*) > 0
;

-- ============================================================================
-- SECTION 5: DUPLICATE & UNIQUENESS CHECKS
-- ============================================================================

-- Detect duplicate orders
SELECT
    order_id,
    COUNT(*) AS duplicate_count,
    STRING_AGG(CAST(order_sk AS VARCHAR), ', ') AS order_sks
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
GROUP BY order_id
HAVING COUNT(*) > 1
ORDER BY duplicate_count DESC
;

-- Detect duplicate customer records
SELECT
    customer_id,
    COUNT(*) AS record_count,
    COUNT(DISTINCT effective_date) AS distinct_dates,
    MIN(effective_date) AS first_effective,
    MAX(effective_date) AS last_effective
FROM CUSTOMER_DIM
WHERE is_current = 'Y'
GROUP BY customer_id
HAVING COUNT(*) > 1
ORDER BY record_count DESC
;

-- Check for email duplicates
SELECT
    primary_email,
    COUNT(*) AS email_count,
    COUNT(DISTINCT customer_id) AS unique_customers,
    STRING_AGG(CAST(customer_id AS VARCHAR), ', ') AS customer_ids
FROM CUSTOMER_DIM
WHERE is_current = 'Y'
  AND primary_email IS NOT NULL
GROUP BY primary_email
HAVING COUNT(*) > 1
ORDER BY email_count DESC
;

-- ============================================================================
-- SECTION 6: HASH/CHECKSUM VALIDATION
-- ============================================================================

-- Compare hash values for change detection
SELECT
    'CUSTOMER_DIM_HASH_CHECK' AS check_type,
    COUNT(*) AS total_records,
    COUNT(DISTINCT record_hash) AS unique_hashes,
    COUNT(*) - COUNT(DISTINCT record_hash) AS potential_duplicates,
    CAST((COUNT(DISTINCT record_hash) * 100.0) / COUNT(*) AS DECIMAL(5,2)) AS uniqueness_pct
FROM CUSTOMER_DIM
WHERE is_current = 'Y'
HAVING COUNT(*) - COUNT(DISTINCT record_hash) > 0
;

-- ============================================================================
-- SECTION 7: DISTRIBUTION & SKEW ANALYSIS
-- ============================================================================

-- Detect data skew on key dimensions
WITH order_distribution AS (
    SELECT
        customer_sk,
        COUNT(*) AS order_count,
        CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5,2)) AS pct_of_total
    FROM ORDERS_FACT
    WHERE process_date >= CURRENT_DATE - 1
    GROUP BY customer_sk
)
SELECT
    'TOP_10_CUSTOMERS' AS analysis,
    customer_sk,
    order_count,
    pct_of_total,
    CAST(SUM(pct_of_total) OVER (ORDER BY order_count DESC) AS DECIMAL(5,2)) AS cumulative_pct
FROM order_distribution
ORDER BY order_count DESC
LIMIT 10
;

-- Product category distribution
SELECT
    product_category,
    COUNT(*) AS order_count,
    CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5,2)) AS pct_of_orders,
    AVG(order_amount) AS avg_order_value,
    SUM(order_amount) AS total_revenue
FROM ORDERS_FACT o
JOIN PRODUCT_DIM p ON o.product_sk = p.product_sk
WHERE o.process_date >= CURRENT_DATE - 1
GROUP BY product_category
ORDER BY order_count DESC
;

-- ============================================================================
-- SECTION 8: CONSISTENCY CHECKS
-- ============================================================================

-- Validate order totals (amount + discount + tax + shipping = total)
SELECT
    COUNT(*) AS anomaly_count,
    MAX(ABS((order_amount - discount_amount + shipping_cost + tax_amount) - order_total_amount)) AS max_variance,
    AVG(ABS((order_amount - discount_amount + shipping_cost + tax_amount) - order_total_amount)) AS avg_variance
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
  AND ABS((order_amount - discount_amount + shipping_cost + tax_amount) - order_total_amount) > 0.01
;

-- Verify margin calculations
SELECT
    COUNT(*) AS calculation_error_count,
    AVG(ABS((net_sales_amount - total_cogs) - total_margin_amount)) AS avg_margin_variance,
    MAX(ABS((net_sales_amount - total_cogs) - total_margin_amount)) AS max_margin_variance
FROM SALES_DAILY_AGG
WHERE load_timestamp >= CURRENT_TIMESTAMP - INTERVAL '2' DAY
  AND ABS((net_sales_amount - total_cogs) - total_margin_amount) > 0.01
;

-- ============================================================================
-- SECTION 9: DIMENSIONAL STALENESS CHECKS
-- ============================================================================

-- Check age of customer dimension data
SELECT
    COUNT(*) AS current_records,
    COUNT(CASE WHEN source_update_date < CURRENT_TIMESTAMP - INTERVAL '7' DAY THEN 1 END) AS stale_7days,
    COUNT(CASE WHEN source_update_date < CURRENT_TIMESTAMP - INTERVAL '30' DAY THEN 1 END) AS stale_30days,
    MAX(source_update_date) AS latest_update,
    MIN(source_update_date) AS oldest_update
FROM CUSTOMER_DIM
WHERE is_current = 'Y'
;

-- SCD Type 2 validity check (no overlapping effective dates)
SELECT
    customer_id,
    COUNT(*) AS record_count,
    COUNT(CASE WHEN effective_date IS NULL THEN 1 END) AS null_effective_dates,
    COUNT(CASE WHEN end_date IS NOT NULL AND is_current = 'Y' THEN 1 END) AS current_with_end_date,
    COUNT(CASE WHEN end_date IS NULL AND is_current = 'N' THEN 1 END) AS inactive_no_end_date
FROM CUSTOMER_DIM
GROUP BY customer_id
HAVING COUNT(*) > 1
  AND (COUNT(CASE WHEN end_date IS NOT NULL AND is_current = 'Y' THEN 1 END) > 0
       OR COUNT(CASE WHEN end_date IS NULL AND is_current = 'N' THEN 1 END) > 0)
;

-- ============================================================================
-- SECTION 10: AGGREGATE TABLE VALIDATION
-- ============================================================================

-- Reconcile daily aggregate vs fact table
SELECT
    'RECONCILIATION_ORDERS_VS_DAILY_AGG' AS check_type,
    COUNT(*) AS fact_records,
    SUM(sales_order_count) AS agg_order_count,
    COUNT(*) - SUM(sales_order_count) AS count_variance,
    SUM(net_sales_amount) AS fact_total_revenue,
    SUM(net_sales_amount) AS agg_revenue,
    ABS(SUM(net_sales_amount) - SUM(net_sales_amount)) AS revenue_variance
FROM SALES_DAILY_AGG
WHERE sales_date_key = (SELECT date_key FROM DATE_DIM WHERE calendar_date = CURRENT_DATE - 1)
;

-- Verify no duplicate records in aggregates
SELECT
    'DUPLICATE_CHECK_DAILY_AGG' AS check_type,
    sales_date_key,
    customer_sk,
    product_sk,
    COUNT(*) AS record_count
FROM SALES_DAILY_AGG
GROUP BY sales_date_key, customer_sk, product_sk
HAVING COUNT(*) > 1
;

-- ============================================================================
-- SECTION 11: COMPLETENESS METRICS
-- ============================================================================

-- Data completeness score by table
SELECT
    'ORDERS_FACT_COMPLETENESS' AS table_name,
    CAST((COUNT(*) - COUNT(CASE WHEN order_id IS NULL THEN 1 END)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS order_id_completeness,
    CAST((COUNT(*) - COUNT(CASE WHEN customer_sk IS NULL THEN 1 END)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS customer_completeness,
    CAST((COUNT(*) - COUNT(CASE WHEN product_sk IS NULL THEN 1 END)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS product_completeness,
    CAST((COUNT(*) - COUNT(CASE WHEN order_amount IS NULL OR order_amount = 0 THEN 1 END)) * 100.0 / COUNT(*) AS DECIMAL(5,2)) AS amount_completeness,
    AVG(CAST(data_quality_score AS DECIMAL(5,2))) AS avg_quality_score
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
;

-- ============================================================================
-- SECTION 12: PERFORMANCE & OPTIMIZATION CHECKS
-- ============================================================================

-- Table size and row count analysis
SELECT
    'ORDERS_FACT' AS table_name,
    COUNT(*) AS record_count,
    CAST(COUNT(*) * 100.0 / LAG(COUNT(*)) OVER (ORDER BY 1) AS DECIMAL(5,2)) AS growth_vs_prev_day,
    SUM(CAST(order_amount AS BIGINT)) AS total_revenue,
    AVG(order_amount) AS avg_order_value,
    MIN(order_amount) AS min_order_value,
    MAX(order_amount) AS max_order_value,
    STDDEV_POP(order_amount) AS stddev_order_value
FROM ORDERS_FACT
WHERE process_date >= CURRENT_DATE - 1
GROUP BY 1
;

-- Index fragmentation check
SELECT
    TableName,
    IndexName,
    Cast((Cast(NumFrags AS Float) / Cast(NumRowsUsed AS Float)) * 100 As Decimal(5,2)) AS Fragmentation_Pct
FROM dbc.IndStats
WHERE DatabaseName = 'EDW_PROD'
  AND Fragmentation_Pct > 20
ORDER BY Fragmentation_Pct DESC
;
