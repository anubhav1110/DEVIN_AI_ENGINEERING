/*
 * Graph: order_processing.mp
 * Purpose: Process raw orders data from external sources, validate, deduplicate, and enrich
 * Owner: Data Engineering Team
 * Last Modified: 2026-02-03
 * SLA: 2 hours from data arrival
 * 
 * Business Logic:
 * 1. Read raw orders from staging area
 * 2. Filter invalid orders (null order_id, invalid dates)
 * 3. Join with customer dimension to enrich customer info
 * 4. Deduplicate based on order_id (keep latest by process_date)
 * 5. Apply business rules (order value validation)
 * 6. Write to processed orders table
 */

graph order_processing {
    
    // Component 1: Read raw orders from file
    // Input Format: Flat file (delimited)
    // Expected Volume: 500K - 2M records per run
    // Partition Key: order_date
    component FileInput orders_raw {
        type: FileReader
        file_path: "${DATA_STAGING}/orders/raw_orders_*.txt"
        delimiter: "|"
        record_delimiter: "\n"
        charset: UTF-8
        mode: SEQUENTIAL
        
        output: {
            order_id: INTEGER,
            customer_id: INTEGER,
            product_id: INTEGER,
            order_date: DATE,
            order_amount: DECIMAL(18,2),
            currency: STRING(3),
            payment_method: STRING(20),
            process_date: TIMESTAMP,
            source_system: STRING(50)
        }
    }
    
    // Component 2: Input validation and filtering
    // Business Rule: Remove orders with NULL keys or invalid amounts
    // Rule: order_amount must be > 0 and <= 999999999.99
    component FilterOp validate_orders {
        type: Filter
        input: orders_raw.output
        filter_condition: {
            order_id IS NOT NULL AND
            customer_id IS NOT NULL AND
            product_id IS NOT NULL AND
            order_date IS NOT NULL AND
            order_amount > 0 AND
            order_amount <= 999999999.99 AND
            order_date >= CURRENT_DATE - 90
        }
        
        rejection_rules: {
            NULL_ORDER_ID: order_id IS NULL,
            NULL_CUSTOMER_ID: customer_id IS NULL,
            INVALID_AMOUNT: order_amount <= 0 OR order_amount > 999999999.99,
            FUTURE_DATE: order_date > CURRENT_DATE,
            STALE_DATE: order_date < CURRENT_DATE - 90
        }
        
        log_rejects: true
        reject_file: "${REJECT_DIR}/order_validation_rejects.txt"
    }
    
    // Component 3: Lookup/Join with customer dimension
    // Join Type: Left Outer Join on customer_id
    // Lookup Table: CUSTOMER_DIM (assumed to be pre-loaded in memory)
    // Cache Strategy: FULL_CACHE (customer dimension is small <1M rows)
    component JoinOp enrich_customer_data {
        type: Join
        left_input: validate_orders.output
        right_input: FileReader {
            file_path: "${DATA_REFERENCE}/customer_dim.txt"
            delimiter: "|"
            type: LOOKUP_TABLE
            cache_size: 1073741824  // 1GB
        }
        
        join_type: LEFT_OUTER_JOIN
        join_key: {
            left: customer_id
            right: customer_id
        }
        
        // Enriched output fields
        output: {
            order_id: INTEGER,
            customer_id: INTEGER,
            product_id: INTEGER,
            order_date: DATE,
            order_amount: DECIMAL(18,2),
            currency: STRING(3),
            payment_method: STRING(20),
            process_date: TIMESTAMP,
            source_system: STRING(50),
            // Customer enrichment fields
            customer_name: STRING(100),
            customer_segment: STRING(20),
            customer_country: STRING(3),
            customer_credit_limit: DECIMAL(18,2),
            customer_status: STRING(20)
        }
    }
    
    // Component 4: Deduplication
    // Business Logic: Keep latest order record (by process_date) per order_id
    // Method: GROUP BY with ROW_NUMBER
    component DedupeOp remove_duplicates {
        type: Dedup
        input: enrich_customer_data.output
        dedup_key: order_id
        order_by: process_date DESC
        keep_count: 1
        
        stats: {
            input_record_count: "STAT_DEDUP_INPUT",
            output_record_count: "STAT_DEDUP_OUTPUT",
            duplicate_count: "STAT_DEDUP_DUPLICATES"
        }
    }
    
    // Component 5: Business validation and rules application
    // Rules:
    // - Order amount must match customer credit limit
    // - Order date cannot be in future
    // - Premium customers bypass certain validations
    component RuleOp apply_business_rules {
        type: Filter
        input: remove_duplicates.output
        
        filter_condition: {
            (customer_segment != 'PREMIUM' AND order_amount <= customer_credit_limit) OR
            (customer_segment == 'PREMIUM') OR
            (order_amount <= 100000)
        }
        
        rules: {
            RULE_1: "Non-premium customers must not exceed credit limit",
            RULE_2: "Order date cannot be more than 90 days old",
            RULE_3: "Premium customers can exceed standard credit limits"
        }
        
        log_rejects: true
        reject_file: "${REJECT_DIR}/order_business_rules_rejects.txt"
    }
    
    // Component 6: Aggregation for reconciliation
    // Generate summary statistics for control totals
    component AggregateOp generate_reconciliation {
        type: Aggregate
        input: apply_business_rules.output
        
        group_by: { customer_segment, currency, order_date }
        
        aggregates: {
            order_count: COUNT(*),
            total_amount: SUM(order_amount),
            avg_amount: AVG(order_amount),
            min_amount: MIN(order_amount),
            max_amount: MAX(order_amount),
            distinct_customers: COUNT(DISTINCT customer_id),
            distinct_products: COUNT(DISTINCT product_id)
        }
        
        output_file: "${STATS_DIR}/order_processing_stats.txt"
    }
    
    // Component 7: Output to processed orders table
    // Target: processed_orders (TERADATA table)
    // Mode: INSERT
    // Partition: order_date
    component FileOutput processed_orders {
        type: FileWriter
        input: apply_business_rules.output
        
        file_path: "${DATA_PROCESSED}/processed_orders/order_date=${order_date}/"
        file_format: PARQUET
        compression: SNAPPY
        partition_by: order_date
        
        control_totals: {
            source: generate_reconciliation.output,
            check_type: RECORD_COUNT,
            tolerance: 0.05
        }
        
        logging: {
            log_file: "${LOG_DIR}/order_processing_${RUN_DATE}.log",
            log_level: INFO
        }
    }
    
    // Component 8: Error handler and reconciliation
    component ErrorHandler reconciliation {
        type: ReconEngine
        
        controls: {
            source_record_count: orders_raw.output | COUNT(*),
            processed_record_count: processed_orders.output | COUNT(*),
            rejected_record_count: validate_orders.rejects | COUNT(*),
            
            tolerance_pct: 0.01,  // 1% tolerance
            critical_check: true
        }
        
        actions_on_failure: {
            ABORT_JOB: processed_record_count == 0,
            NOTIFY_OPERATOR: source_record_count > processed_record_count + rejected_record_count,
            LOG_WARNING: tolerance_pct exceeded
        }
    }
    
}

// Configuration Section
config {
    // Performance tuning
    performance: {
        parallel_degree: 8,
        buffer_size_mb: 512,
        sort_method: DISK,
        sort_memory_mb: 2048
    }
    
    // Resource constraints
    resources: {
        max_memory_mb: 8192,
        max_cpu_cores: 8,
        temp_spool_gb: 100
    }
    
    // Retry policy
    retry_policy: {
        max_retries: 3,
        initial_delay_sec: 60,
        max_delay_sec: 600
    }
    
    // Environment variables
    environment: {
        DATA_STAGING: "/data/staging",
        DATA_REFERENCE: "/data/reference",
        DATA_PROCESSED: "/data/processed",
        REJECT_DIR: "/data/rejects",
        STATS_DIR: "/data/stats",
        LOG_DIR: "/data/logs",
        RUN_DATE: "${CURRENT_DATE}"
    }
}
