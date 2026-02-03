-- ============================================================================
-- SQL: table_creation.sql
-- Purpose: Teradata DDL for all fact and dimension tables
-- Environment: PRODUCTION EDW (Teradata database)
-- Owner: Data Engineering Team
-- Last Modified: 2026-02-03
-- ============================================================================

-- ============================================================================
-- DIMENSION TABLES
-- ============================================================================

-- Customer Dimension (SCD Type 2)
CREATE TABLE CUSTOMER_DIM
(
    customer_sk           BIGINT PRIMARY KEY,
    customer_id           INTEGER NOT NULL,
    customer_name         VARCHAR(100) NOT NULL,
    first_name            VARCHAR(50),
    last_name             VARCHAR(50),
    middle_name           VARCHAR(50),
    primary_email         VARCHAR(100) UNIQUE NOT NULL,
    secondary_email       VARCHAR(100),
    phone_number          VARCHAR(20),
    mobile_number         VARCHAR(20),
    gender                VARCHAR(10),
    date_of_birth         DATE,
    age                   SMALLINT,
    street_address        VARCHAR(100),
    street_address_line2  VARCHAR(100),
    city                  VARCHAR(50),
    state_province        VARCHAR(50),
    postal_code           VARCHAR(20),
    country_code          CHAR(3),
    region                VARCHAR(30),
    time_zone             VARCHAR(50),
    crm_account_type      VARCHAR(20),
    customer_status       VARCHAR(20) NOT NULL,
    account_created_date  DATE,
    account_activation_date DATE,
    last_activity_date    DATE,
    last_purchase_date    DATE,
    marketing_segment     VARCHAR(50),
    customer_segment      VARCHAR(20),
    lifetime_purchase_count INTEGER DEFAULT 0,
    lifetime_purchase_amount DECIMAL(18,2) DEFAULT 0.00,
    average_order_value   DECIMAL(18,2),
    customer_lifetime_value_score DECIMAL(5,2),
    risk_churn_score      DECIMAL(5,2),
    email_subscription    VARCHAR(3),
    sms_consent           VARCHAR(3),
    push_notification_consent VARCHAR(3),
    channel_preference    VARCHAR(20),
    record_hash           VARCHAR(128),
    effective_date        DATE NOT NULL,
    end_date              DATE,
    is_current            VARCHAR(1) NOT NULL,
    dw_created_date       TIMESTAMP NOT NULL,
    dw_modified_date      TIMESTAMP NOT NULL,
    source_update_date    TIMESTAMP,
    
    PRIMARY KEY (customer_sk)
)
ORDER BY
    is_current,
    customer_id,
    effective_date
PARTITION BY
    RANGE_N(is_current BETWEEN 'Y' AND 'N' EACH VALUES)
;

CREATE INDEX idx_customer_dim_natural_key ON CUSTOMER_DIM (customer_id, effective_date);
CREATE INDEX idx_customer_dim_segment ON CUSTOMER_DIM (customer_segment) WHERE is_current = 'Y';
CREATE INDEX idx_customer_dim_email ON CUSTOMER_DIM (primary_email) WHERE is_current = 'Y';

-- Product Dimension
CREATE TABLE PRODUCT_DIM
(
    product_sk            BIGINT PRIMARY KEY,
    product_id            INTEGER NOT NULL UNIQUE,
    product_name          VARCHAR(255) NOT NULL,
    product_category      VARCHAR(50) NOT NULL,
    product_subcategory   VARCHAR(50),
    product_line          VARCHAR(50),
    product_description   VARCHAR(1000),
    unit_cost             DECIMAL(18,2),
    list_price            DECIMAL(18,2) NOT NULL,
    effective_price       DECIMAL(18,2),
    supplier_id           INTEGER,
    supplier_name         VARCHAR(100),
    brand_name            VARCHAR(50),
    sku                   VARCHAR(50),
    barcode               VARCHAR(50),
    product_status        VARCHAR(20),
    effective_date        DATE NOT NULL,
    end_date              DATE,
    is_current            VARCHAR(1) NOT NULL,
    dw_created_date       TIMESTAMP NOT NULL,
    dw_modified_date      TIMESTAMP NOT NULL
)
ORDER BY product_id
PARTITION BY RANGE_N(is_current BETWEEN 'Y' AND 'N' EACH VALUES)
;

CREATE INDEX idx_product_dim_category ON PRODUCT_DIM (product_category, product_subcategory);
CREATE INDEX idx_product_dim_supplier ON PRODUCT_DIM (supplier_id);

-- Date Dimension
CREATE TABLE DATE_DIM
(
    date_key              INTEGER PRIMARY KEY,
    calendar_date         DATE NOT NULL UNIQUE,
    year_number           SMALLINT NOT NULL,
    quarter_number        SMALLINT NOT NULL,
    month_number          SMALLINT NOT NULL,
    day_of_month          SMALLINT NOT NULL,
    day_of_week           SMALLINT NOT NULL,
    day_name              VARCHAR(20) NOT NULL,
    is_weekend            VARCHAR(1),
    is_holiday            VARCHAR(1),
    holiday_name          VARCHAR(50),
    fiscal_year           SMALLINT,
    fiscal_quarter        SMALLINT,
    fiscal_month          SMALLINT,
    week_number           SMALLINT
)
ORDER BY calendar_date
;

-- ============================================================================
-- FACT TABLES
-- ============================================================================

-- Orders Fact Table (Raw transactions)
CREATE TABLE ORDERS_FACT
(
    order_sk              BIGINT PRIMARY KEY,
    order_id              BIGINT NOT NULL UNIQUE,
    order_reference_number VARCHAR(50),
    customer_sk           BIGINT NOT NULL,
    product_sk            BIGINT NOT NULL,
    order_date_key        INTEGER NOT NULL,
    ship_date_key         INTEGER,
    delivery_date_key     INTEGER,
    
    order_quantity        INTEGER NOT NULL,
    unit_price            DECIMAL(18,2) NOT NULL,
    order_amount          DECIMAL(18,2) NOT NULL,
    discount_amount       DECIMAL(18,2),
    discount_percentage   DECIMAL(5,2),
    shipping_cost         DECIMAL(18,2),
    tax_amount            DECIMAL(18,2),
    order_total_amount    DECIMAL(18,2) NOT NULL,
    currency              CHAR(3),
    exchange_rate         DECIMAL(10,6),
    
    payment_method        VARCHAR(20) NOT NULL,
    payment_status        VARCHAR(20),
    payment_date          DATE,
    
    order_status          VARCHAR(20) NOT NULL,
    return_status         VARCHAR(20),
    is_priority_order     VARCHAR(1),
    on_time_delivery_flag VARCHAR(1),
    
    source_system         VARCHAR(50),
    warehouse_id          SMALLINT,
    
    order_datetime        TIMESTAMP NOT NULL,
    created_date          TIMESTAMP NOT NULL,
    modified_date         TIMESTAMP NOT NULL,
    process_date          TIMESTAMP NOT NULL,
    data_quality_score    DECIMAL(5,2),
    
    FOREIGN KEY (customer_sk) REFERENCES CUSTOMER_DIM (customer_sk),
    FOREIGN KEY (product_sk) REFERENCES PRODUCT_DIM (product_sk),
    FOREIGN KEY (order_date_key) REFERENCES DATE_DIM (date_key)
)
ORDER BY order_date_key, customer_sk
PARTITION BY
    RANGE_N(order_date_key BETWEEN DATE '2020-01-01' AND DATE '2030-12-31'
                         EACH INTERVAL '1' MONTH)
;

CREATE INDEX idx_orders_customer ON ORDERS_FACT (customer_sk);
CREATE INDEX idx_orders_product ON ORDERS_FACT (product_sk);
CREATE INDEX idx_orders_status ON ORDERS_FACT (order_status);
CREATE INDEX idx_orders_process_date ON ORDERS_FACT (process_date);

-- Daily Sales Aggregate Table
CREATE TABLE SALES_DAILY_AGG
(
    sales_sk              BIGINT PRIMARY KEY,
    sales_date_key        INTEGER NOT NULL,
    customer_sk           BIGINT NOT NULL,
    product_sk            BIGINT NOT NULL,
    warehouse_id          SMALLINT,
    sales_channel         VARCHAR(20),
    
    sales_order_count     INTEGER NOT NULL,
    sales_quantity        INTEGER NOT NULL,
    unique_customers      INTEGER,
    
    gross_sales_amount    DECIMAL(18,2),
    total_discount_amount DECIMAL(18,2),
    net_sales_amount      DECIMAL(18,2) NOT NULL,
    total_shipping_cost   DECIMAL(18,2),
    total_tax_amount      DECIMAL(18,2),
    total_revenue         DECIMAL(18,2) NOT NULL,
    
    total_cogs            DECIMAL(18,2),
    total_margin_amount   DECIMAL(18,2),
    margin_percentage     DECIMAL(5,2),
    operating_profit      DECIMAL(18,2),
    
    cash_collected        DECIMAL(18,2),
    accounts_receivable   DECIMAL(18,2),
    
    fulfilled_order_count INTEGER,
    cancelled_order_count INTEGER,
    return_order_count    INTEGER,
    return_amount         DECIMAL(18,2),
    
    on_time_delivery_count INTEGER,
    on_time_delivery_rate DECIMAL(5,2),
    average_fulfillment_days DECIMAL(5,2),
    customer_satisfaction_score DECIMAL(5,2),
    
    data_quality_score    DECIMAL(5,2),
    load_timestamp        TIMESTAMP NOT NULL,
    last_update_timestamp TIMESTAMP NOT NULL,
    etl_process_id        VARCHAR(50),
    
    FOREIGN KEY (customer_sk) REFERENCES CUSTOMER_DIM (customer_sk),
    FOREIGN KEY (product_sk) REFERENCES PRODUCT_DIM (product_sk),
    FOREIGN KEY (sales_date_key) REFERENCES DATE_DIM (date_key)
)
ORDER BY sales_date_key, customer_sk, product_sk
PARTITION BY
    RANGE_N(sales_date_key BETWEEN DATE '2020-01-01' AND DATE '2030-12-31'
                          EACH INTERVAL '1' MONTH)
;

CREATE INDEX idx_sales_daily_customer ON SALES_DAILY_AGG (customer_sk);
CREATE INDEX idx_sales_daily_channel ON SALES_DAILY_AGG (sales_channel);
CREATE INDEX idx_sales_daily_margin ON SALES_DAILY_AGG (margin_percentage);

-- Monthly Sales Summary Table
CREATE TABLE SALES_MONTHLY_AGG
(
    sales_month_sk        BIGINT PRIMARY KEY,
    year_number           SMALLINT NOT NULL,
    quarter_number        SMALLINT NOT NULL,
    month_number          SMALLINT NOT NULL,
    month_start_date      DATE NOT NULL,
    month_end_date        DATE NOT NULL,
    
    total_orders          BIGINT NOT NULL,
    total_revenue         DECIMAL(18,2) NOT NULL,
    total_margin          DECIMAL(18,2),
    total_customers       BIGINT,
    total_products        BIGINT,
    total_categories      BIGINT,
    
    avg_margin_percentage DECIMAL(5,2),
    revenue_per_customer  DECIMAL(18,2),
    
    high_value_txns       BIGINT,
    peak_period_revenue   DECIMAL(18,2),
    weekend_revenue       DECIMAL(18,2),
    
    ytd_revenue           DECIMAL(18,2),
    qtd_revenue           DECIMAL(18,2),
    prior_month_revenue   DECIMAL(18,2),
    mom_revenue_growth    DECIMAL(5,2),
    yoy_revenue_growth    DECIMAL(5,2),
    avg_growth_3m         DECIMAL(5,2),
    
    load_timestamp        TIMESTAMP NOT NULL,
    last_update_timestamp TIMESTAMP NOT NULL
)
ORDER BY year_number, month_number
;

-- Staging Table for ETL Rejects
CREATE TABLE ETL_REJECT_LOG
(
    reject_id             BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_name              VARCHAR(100) NOT NULL,
    job_id                VARCHAR(50) NOT NULL,
    process_date          TIMESTAMP NOT NULL,
    source_file           VARCHAR(500),
    record_number         BIGINT,
    reject_reason         VARCHAR(500),
    reject_code           VARCHAR(50),
    raw_record_data       VARCHAR(5000),
    created_timestamp     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
)
ORDER BY process_date, job_name
PARTITION BY RANGE_N(process_date BETWEEN DATE '2020-01-01' AND DATE '2030-12-31'
                                     EACH INTERVAL '1' MONTH)
;

CREATE INDEX idx_reject_log_job ON ETL_REJECT_LOG (job_name, process_date);
CREATE INDEX idx_reject_log_reason ON ETL_REJECT_LOG (reject_code);

-- ============================================================================
-- METADATA & AUDIT TABLES
-- ============================================================================

-- ETL Job Execution Log
CREATE TABLE ETL_JOB_LOG
(
    job_log_id            BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_name              VARCHAR(100) NOT NULL,
    job_id                VARCHAR(50) NOT NULL,
    job_start_time        TIMESTAMP NOT NULL,
    job_end_time          TIMESTAMP,
    job_status            VARCHAR(20) NOT NULL,
    job_duration_seconds  BIGINT,
    records_read          BIGINT,
    records_written       BIGINT,
    records_rejected      BIGINT,
    exit_code             SMALLINT,
    error_message         VARCHAR(2000),
    data_quality_score    DECIMAL(5,2),
    sla_met_flag          VARCHAR(1),
    created_timestamp     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
)
ORDER BY job_start_time DESC
PARTITION BY RANGE_N(job_start_time BETWEEN DATE '2020-01-01' AND DATE '2030-12-31'
                                      EACH INTERVAL '1' MONTH)
;

CREATE INDEX idx_job_log_status ON ETL_JOB_LOG (job_status);
CREATE INDEX idx_job_log_name ON ETL_JOB_LOG (job_name, job_start_time);

-- Data Quality Metrics
CREATE TABLE DATA_QUALITY_METRICS
(
    quality_metric_id     BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    table_name            VARCHAR(100) NOT NULL,
    metric_date           DATE NOT NULL,
    record_count          BIGINT,
    null_count            BIGINT,
    duplicate_count       BIGINT,
    valid_record_count    BIGINT,
    data_quality_score    DECIMAL(5,2),
    last_modified_by      VARCHAR(50),
    created_timestamp     TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
)
ORDER BY table_name, metric_date DESC
;

-- ============================================================================
-- GRANT PERMISSIONS
-- ============================================================================

GRANT SELECT ON CUSTOMER_DIM TO role_analytics_read;
GRANT SELECT ON PRODUCT_DIM TO role_analytics_read;
GRANT SELECT ON DATE_DIM TO role_analytics_read;
GRANT SELECT ON ORDERS_FACT TO role_analytics_read;
GRANT SELECT ON SALES_DAILY_AGG TO role_analytics_read;
GRANT SELECT ON SALES_MONTHLY_AGG TO role_analytics_read;

GRANT SELECT, INSERT, UPDATE ON ORDERS_FACT TO role_etl_process;
GRANT SELECT, INSERT, UPDATE ON SALES_DAILY_AGG TO role_etl_process;
GRANT SELECT, INSERT, UPDATE ON SALES_MONTHLY_AGG TO role_etl_process;

GRANT SELECT, INSERT ON ETL_REJECT_LOG TO role_etl_process;
GRANT SELECT, INSERT ON ETL_JOB_LOG TO role_etl_process;

-- ============================================================================
-- STATISTICS & INDEXES
-- ============================================================================

-- Collect initial statistics
COLLECT STATS ON CUSTOMER_DIM COLUMN (customer_id, customer_segment, country_code);
COLLECT STATS ON PRODUCT_DIM COLUMN (product_category, supplier_id);
COLLECT STATS ON ORDERS_FACT COLUMN (customer_sk, product_sk, order_date_key);
COLLECT STATS ON SALES_DAILY_AGG COLUMN (sales_date_key, customer_sk);

-- Enable statistics logging
UPDATE STATISTICS ON CUSTOMER_DIM FOR ALL COLUMNS;
UPDATE STATISTICS ON PRODUCT_DIM FOR ALL COLUMNS;
UPDATE STATISTICS ON ORDERS_FACT FOR ALL COLUMNS;
