/*
 * Graph: customer_enrichment.mp
 * Purpose: Build and maintain customer dimension table with enriched attributes
 * Owner: Data Engineering Team
 * Last Modified: 2026-02-03
 * SLA: Daily overnight batch (1 AM - 6 AM)
 * 
 * Business Logic:
 * 1. Read raw customer data from multiple sources (CRM, marketing, operations)
 * 2. Apply data quality checks and standardization
 * 3. Perform complex multi-way joins to enrich customer attributes
 * 4. Calculate customer metrics (lifetime value, risk score, engagement level)
 * 5. Generate SCD Type 2 changes for historical tracking
 * 6. Write to customer dimension with effective dates
 */

graph customer_enrichment {
    
    // ============================================================================
    // Section 1: Data Ingestion from Multiple Sources
    // ============================================================================
    
    // Source 1: CRM System
    component FileInput crm_customers {
        type: FileReader
        file_path: "${DATA_STAGING}/crm/customers_*.txt"
        delimiter: "|"
        charset: UTF-8
        
        output: {
            customer_id: INTEGER,
            customer_name: STRING(100),
            primary_email: STRING(100),
            phone_number: STRING(20),
            crm_account_type: STRING(20),
            account_created_date: DATE,
            last_purchase_date: DATE,
            lifetime_purchases: INTEGER,
            crm_status: STRING(20),
            crm_source_date: TIMESTAMP
        }
    }
    
    // Source 2: Marketing Database
    component FileInput marketing_attributes {
        type: FileReader
        file_path: "${DATA_STAGING}/marketing/customer_attributes_*.txt"
        delimiter: "|"
        charset: UTF-8
        
        output: {
            customer_id: INTEGER,
            marketing_segment: STRING(50),
            channel_preference: STRING(20),
            email_subscription: STRING(3),
            sms_consent: STRING(3),
            campaign_response_rate: DECIMAL(5,2),
            marketing_source_date: TIMESTAMP
        }
    }
    
    // Source 3: Geographic & Demographics Database
    component FileInput geo_demographics {
        type: FileReader
        file_path: "${DATA_STAGING}/demographics/customer_geo_*.txt"
        delimiter: "|"
        charset: UTF-8
        
        output: {
            customer_id: INTEGER,
            country_code: STRING(3),
            state_province: STRING(50),
            city: STRING(50),
            postal_code: STRING(20),
            region: STRING(30),
            time_zone: STRING(30),
            geo_source_date: TIMESTAMP
        }
    }
    
    // ============================================================================
    // Section 2: Data Quality & Standardization
    // ============================================================================
    
    component FilterOp validate_crm_data {
        type: Filter
        input: crm_customers.output
        filter_condition: {
            customer_id IS NOT NULL AND
            customer_id > 0 AND
            customer_name IS NOT NULL AND
            LENGTH(TRIM(customer_name)) > 0 AND
            primary_email IS NOT NULL AND
            primary_email MATCHES '[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}' AND
            crm_status IN ('ACTIVE', 'INACTIVE', 'SUSPENDED', 'PROSPECT')
        }
        rejection_rules: {
            NULL_CUSTOMER_ID: customer_id IS NULL OR customer_id <= 0,
            NULL_CUSTOMER_NAME: customer_name IS NULL,
            INVALID_EMAIL: NOT (primary_email MATCHES '[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}'),
            INVALID_STATUS: crm_status NOT IN ('ACTIVE', 'INACTIVE', 'SUSPENDED', 'PROSPECT')
        }
        log_rejects: true
    }
    
    component FilterOp validate_marketing_data {
        type: Filter
        input: marketing_attributes.output
        filter_condition: {
            customer_id IS NOT NULL AND
            customer_id > 0 AND
            marketing_segment IS NOT NULL AND
            campaign_response_rate >= 0 AND
            campaign_response_rate <= 100
        }
        log_rejects: true
    }
    
    component FilterOp validate_geo_data {
        type: Filter
        input: geo_demographics.output
        filter_condition: {
            customer_id IS NOT NULL AND
            customer_id > 0 AND
            country_code IS NOT NULL AND
            LENGTH(country_code) = 3
        }
        log_rejects: true
    }
    
    // ============================================================================
    // Section 3: Multi-Way Joins for Enrichment
    // ============================================================================
    
    component JoinOp join_crm_marketing {
        type: Join
        left_input: validate_crm_data.output
        right_input: validate_marketing_data.output
        
        join_type: LEFT_OUTER_JOIN
        join_key: {
            left: customer_id
            right: customer_id
        }
        
        output: {
            customer_id: INTEGER,
            customer_name: STRING(100),
            primary_email: STRING(100),
            phone_number: STRING(20),
            crm_account_type: STRING(20),
            account_created_date: DATE,
            last_purchase_date: DATE,
            lifetime_purchases: INTEGER,
            crm_status: STRING(20),
            crm_source_date: TIMESTAMP,
            marketing_segment: STRING(50),
            channel_preference: STRING(20),
            email_subscription: STRING(3),
            sms_consent: STRING(3),
            campaign_response_rate: DECIMAL(5,2),
            marketing_source_date: TIMESTAMP
        }
    }
    
    component JoinOp join_with_geo {
        type: Join
        left_input: join_crm_marketing.output
        right_input: validate_geo_data.output
        
        join_type: LEFT_OUTER_JOIN
        join_key: {
            left: customer_id
            right: customer_id
        }
        
        output: {
            customer_id: INTEGER,
            customer_name: STRING(100),
            primary_email: STRING(100),
            phone_number: STRING(20),
            crm_account_type: STRING(20),
            account_created_date: DATE,
            last_purchase_date: DATE,
            lifetime_purchases: INTEGER,
            crm_status: STRING(20),
            marketing_segment: STRING(50),
            channel_preference: STRING(20),
            email_subscription: STRING(3),
            sms_consent: STRING(3),
            campaign_response_rate: DECIMAL(5,2),
            country_code: STRING(3),
            state_province: STRING(50),
            city: STRING(50),
            postal_code: STRING(20),
            region: STRING(30),
            time_zone: STRING(30),
            latest_source_date: TIMESTAMP
        }
    }
    
    // ============================================================================
    // Section 4: Calculate Customer Metrics & Derived Attributes
    // ============================================================================
    
    component DerivationOp calculate_customer_metrics {
        type: Derivation
        input: join_with_geo.output
        
        derivations: {
            // Recency, Frequency, Monetary Analysis
            days_since_last_purchase: (CURRENT_DATE - last_purchase_date),
            is_active_customer: CASE
                WHEN days_since_last_purchase <= 90 THEN 'YES'
                WHEN days_since_last_purchase <= 365 THEN 'DORMANT'
                ELSE 'INACTIVE'
            END,
            
            // Lifetime Value Scoring
            ltv_score: CASE
                WHEN lifetime_purchases > 100 AND lifetime_purchases <= 500 THEN 'GOLD'
                WHEN lifetime_purchases > 500 THEN 'PLATINUM'
                WHEN lifetime_purchases > 20 AND lifetime_purchases <= 100 THEN 'SILVER'
                WHEN lifetime_purchases > 0 AND lifetime_purchases <= 20 THEN 'BRONZE'
                ELSE 'PROSPECT'
            END,
            
            // Risk Scoring
            risk_score: CASE
                WHEN crm_status = 'SUSPENDED' THEN 100
                WHEN is_active_customer = 'INACTIVE' THEN 75
                WHEN campaign_response_rate < 5 THEN 60
                WHEN campaign_response_rate < 15 THEN 40
                ELSE 20
            END,
            
            // Engagement Level
            engagement_level: CASE
                WHEN email_subscription = 'YES' AND sms_consent = 'YES' 
                     AND campaign_response_rate > 30 THEN 'HIGHLY_ENGAGED'
                WHEN email_subscription = 'YES' OR campaign_response_rate > 20 THEN 'ENGAGED'
                WHEN email_subscription = 'NO' AND sms_consent = 'NO' THEN 'NO_CONSENT'
                ELSE 'LOW_ENGAGEMENT'
            END,
            
            // Data Quality Flags
            has_valid_email: CASE WHEN primary_email IS NOT NULL 
                                   AND primary_email MATCHES '.*@.*' THEN 1 ELSE 0 END,
            has_phone: CASE WHEN phone_number IS NOT NULL THEN 1 ELSE 0 END,
            has_geo_data: CASE WHEN country_code IS NOT NULL THEN 1 ELSE 0 END,
            
            // Dimensionality
            record_hash: HASH(
                customer_id, customer_name, primary_email, crm_status, 
                marketing_segment, country_code
            ),
            enrichment_timestamp: CURRENT_TIMESTAMP
        }
        
        output_extends_input: true
    }
    
    // ============================================================================
    // Section 5: SCD Type 2 Processing (Slowly Changing Dimension)
    // ============================================================================
    
    component FileInput existing_customer_dim {
        type: FileReader
        file_path: "${DATA_WAREHOUSE}/customer_dim_current.txt"
        delimiter: "|"
        type: LOOKUP_TABLE
        cache_size: 2147483648  // 2GB cache for SCD comparison
        
        output: {
            customer_id: INTEGER,
            customer_name: STRING(100),
            primary_email: STRING(100),
            phone_number: STRING(20),
            crm_account_type: STRING(20),
            account_created_date: DATE,
            crm_status: STRING(20),
            marketing_segment: STRING(50),
            country_code: STRING(3),
            ltv_score: STRING(20),
            risk_score: INTEGER,
            engagement_level: STRING(20),
            record_hash: STRING(128),
            effective_date: DATE,
            end_date: DATE,
            is_current: STRING(1)
        }
    }
    
    component JoinOp match_existing_records {
        type: Join
        left_input: calculate_customer_metrics.output
        right_input: existing_customer_dim.output
        
        join_type: FULL_OUTER_JOIN
        join_key: {
            left: customer_id
            right: customer_id
        }
        
        join_condition: "is_current = 'Y'"
    }
    
    component DerivationOp identify_changes {
        type: Derivation
        input: match_existing_records.output
        
        derivations: {
            change_type: CASE
                WHEN right.customer_id IS NULL THEN 'NEW'
                WHEN left.customer_id IS NULL THEN 'DELETE'
                WHEN left.record_hash = right.record_hash THEN 'NO_CHANGE'
                ELSE 'UPDATE'
            END,
            
            effective_date: CASE
                WHEN change_type IN ('NEW', 'UPDATE') THEN CURRENT_DATE
                ELSE right.effective_date
            END,
            
            end_date: CASE
                WHEN change_type = 'UPDATE' THEN CURRENT_DATE - 1
                WHEN change_type = 'DELETE' THEN CURRENT_DATE
                ELSE NULL
            END
        }
    }
    
    component FilterOp filter_changes_only {
        type: Filter
        input: identify_changes.output
        filter_condition: change_type IN ('NEW', 'UPDATE')
        
        output: {
            customer_id: INTEGER,
            customer_name: STRING(100),
            primary_email: STRING(100),
            phone_number: STRING(20),
            crm_account_type: STRING(20),
            account_created_date: DATE,
            crm_status: STRING(20),
            marketing_segment: STRING(50),
            channel_preference: STRING(20),
            country_code: STRING(3),
            ltv_score: STRING(20),
            risk_score: INTEGER,
            engagement_level: STRING(20),
            record_hash: STRING(128),
            effective_date: DATE,
            end_date: DATE,
            is_current: "Y"
        }
    }
    
    // ============================================================================
    // Section 6: Final Aggregation & Output
    // ============================================================================
    
    component AggregateOp customer_summary_stats {
        type: Aggregate
        input: calculate_customer_metrics.output
        
        group_by: { ltv_score, engagement_level, is_active_customer }
        
        aggregates: {
            customer_count: COUNT(*),
            avg_risk_score: AVG(risk_score),
            avg_campaign_response: AVG(campaign_response_rate),
            avg_ltv_purchases: AVG(lifetime_purchases),
            country_count: COUNT(DISTINCT country_code)
        }
    }
    
    component FileOutput updated_customer_dim {
        type: FileWriter
        input: filter_changes_only.output
        
        file_path: "${DATA_WAREHOUSE}/customer_dim_updates_${RUN_DATE}/"
        file_format: PARQUET
        compression: SNAPPY
        
        logging: {
            log_file: "${LOG_DIR}/customer_enrichment_${RUN_DATE}.log",
            log_level: INFO
        }
    }
    
    component FileOutput customer_metrics_report {
        type: FileWriter
        input: customer_summary_stats.output
        
        file_path: "${REPORTS_DIR}/customer_metrics_${RUN_DATE}.txt"
        file_format: DELIMITED
        delimiter: "|"
    }
    
}

config {
    performance: {
        parallel_degree: 16,
        buffer_size_mb: 1024,
        sort_method: DISK,
        distributed_sort: true
    }
    
    resources: {
        max_memory_mb: 16384,
        max_cpu_cores: 16,
        temp_spool_gb: 500
    }
    
    environment: {
        DATA_STAGING: "/data/staging",
        DATA_WAREHOUSE: "/data/warehouse",
        REPORTS_DIR: "/data/reports",
        LOG_DIR: "/data/logs",
        RUN_DATE: "${CURRENT_DATE}"
    }
}
