/*
 * Graph: daily_sales_aggregation.mp
 * Purpose: Aggregate daily sales transactions into multiple dimensional levels
 * Owner: Data Engineering Team
 * Last Modified: 2026-02-03
 * SLA: 3 hours from transaction completion
 * 
 * Business Logic:
 * 1. Read processed order transactions
 * 2. Join with customer and product dimensions
 * 3. Apply business metrics and KPIs
 * 4. Aggregate at multiple levels (day/month/quarter)
 * 5. Calculate running totals and trends
 * 6. Write to fact and aggregate tables
 * 
 * Performance Note: This graph processes 5-10M transactions daily
 * and outputs 50K-200K aggregated records
 */

graph daily_sales_aggregation {
    
    // ============================================================================
    // Section 1: Read Source Transaction Data
    // ============================================================================
    
    component FileInput orders_processed {
        type: FileReader
        file_path: "${DATA_PROCESSED}/processed_orders/order_date=${PROCESS_DATE}/*.parquet"
        file_format: PARQUET
        charset: UTF-8
        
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
            customer_name: STRING(100),
            customer_segment: STRING(20),
            customer_country: STRING(3),
            customer_status: STRING(20)
        }
        
        read_statistics: {
            estimated_records: 5000000,
            estimated_size_gb: 25
        }
    }
    
    // ============================================================================
    // Section 2: Join with Reference Dimensions
    // ============================================================================
    
    component FileInput product_dim {
        type: FileReader
        file_path: "${DATA_REFERENCE}/product_dim.txt"
        delimiter: "|"
        type: LOOKUP_TABLE
        cache_size: 536870912  // 512MB cache (product dim is ~50K records)
        
        output: {
            product_id: INTEGER,
            product_name: STRING(255),
            product_category: STRING(50),
            product_subcategory: STRING(50),
            product_line: STRING(50),
            unit_cost: DECIMAL(18,2),
            list_price: DECIMAL(18,2),
            supplier_id: INTEGER
        }
    }
    
    component FileInput date_dim {
        type: FileReader
        file_path: "${DATA_REFERENCE}/date_dim.txt"
        delimiter: "|"
        type: LOOKUP_TABLE
        cache_size: 52428800  // 50MB cache (date dim is small)
        
        output: {
            date_key: INTEGER,
            calendar_date: DATE,
            year_number: INTEGER,
            quarter_number: INTEGER,
            month_number: INTEGER,
            day_of_month: INTEGER,
            day_of_week: INTEGER,
            day_name: STRING(20),
            is_weekend: STRING(1),
            is_holiday: STRING(1),
            fiscal_year: INTEGER,
            fiscal_quarter: INTEGER
        }
    }
    
    component JoinOp enrich_with_product {
        type: Join
        left_input: orders_processed.output
        right_input: product_dim.output
        
        join_type: LEFT_OUTER_JOIN
        join_key: {
            left: product_id
            right: product_id
        }
        
        output_extends_left: true
        output_adds: {
            product_name: STRING(255),
            product_category: STRING(50),
            product_subcategory: STRING(50),
            product_line: STRING(50),
            unit_cost: DECIMAL(18,2),
            list_price: DECIMAL(18,2)
        }
    }
    
    component JoinOp enrich_with_date {
        type: Join
        left_input: enrich_with_product.output
        right_input: date_dim.output
        
        join_type: LEFT_OUTER_JOIN
        join_key: {
            left: order_date
            right: calendar_date
        }
        
        output_extends_left: true
        output_adds: {
            year_number: INTEGER,
            quarter_number: INTEGER,
            month_number: INTEGER,
            day_of_week: INTEGER,
            is_weekend: STRING(1),
            is_holiday: STRING(1)
        }
    }
    
    // ============================================================================
    // Section 3: Calculate Derived Metrics
    // ============================================================================
    
    component DerivationOp calculate_kpis {
        type: Derivation
        input: enrich_with_date.output
        
        derivations: {
            // Financial Metrics
            gross_revenue: order_amount,
            
            product_margin: (order_amount - (unit_cost * 
                            (order_amount / list_price))),
            
            margin_percentage: ((order_amount - (unit_cost * 
                                (order_amount / list_price))) / order_amount * 100),
            
            // Customer Metrics
            customer_type: CASE
                WHEN customer_segment IN ('GOLD', 'PLATINUM') THEN 'HIGH_VALUE'
                WHEN customer_segment = 'SILVER' THEN 'MEDIUM_VALUE'
                ELSE 'LOW_VALUE'
            END,
            
            // Product Metrics
            product_popularity: CASE
                WHEN product_line = 'PREMIUM' THEN 'TIER_1'
                WHEN product_line = 'STANDARD' THEN 'TIER_2'
                ELSE 'TIER_3'
            END,
            
            // Transaction Metrics
            transaction_type: CASE
                WHEN order_amount > 10000 THEN 'HIGH_VALUE_TRANSACTION'
                WHEN order_amount > 1000 THEN 'MEDIUM_VALUE_TRANSACTION'
                ELSE 'STANDARD_TRANSACTION'
            END,
            
            // Temporal Metrics
            is_peak_period: CASE
                WHEN month_number IN (11, 12) THEN 'YES'
                WHEN month_number IN (1, 5) THEN 'MODERATE'
                ELSE 'OFF_PEAK'
            END,
            
            is_weekend_sale: is_weekend,
            
            // Quality Flags
            is_valid_transaction: CASE
                WHEN order_amount > 0 AND customer_id > 0 AND 
                     product_id > 0 AND product_category IS NOT NULL
                THEN 1
                ELSE 0
            END,
            
            transaction_quality_score: (
                is_valid_transaction * 100 +
                (CASE WHEN customer_status = 'ACTIVE' THEN 20 ELSE 0 END) +
                (CASE WHEN margin_percentage > 30 THEN 15 ELSE 0 END) +
                (CASE WHEN is_weekend_sale = 'N' THEN 10 ELSE 0 END)
            ) / 145 * 100
        }
        
        output_extends_input: true
    }
    
    // ============================================================================
    // Section 4: Multi-Level Aggregations
    // ============================================================================
    
    // Daily aggregation by customer
    component AggregateOp agg_daily_by_customer {
        type: Aggregate
        input: calculate_kpis.output
        
        group_by: { order_date, customer_id, customer_name, customer_segment }
        
        aggregates: {
            order_count: COUNT(*),
            total_revenue: SUM(gross_revenue),
            total_margin: SUM(product_margin),
            avg_order_value: AVG(order_amount),
            min_order_value: MIN(order_amount),
            max_order_value: MAX(order_amount),
            distinct_products: COUNT(DISTINCT product_id),
            distinct_categories: COUNT(DISTINCT product_category),
            avg_quality_score: AVG(transaction_quality_score)
        }
        
        output: {
            order_date: DATE,
            customer_id: INTEGER,
            customer_name: STRING(100),
            customer_segment: STRING(20),
            order_count: INTEGER,
            total_revenue: DECIMAL(18,2),
            total_margin: DECIMAL(18,2),
            avg_order_value: DECIMAL(18,2),
            distinct_products: INTEGER
        }
    }
    
    // Daily aggregation by product category
    component AggregateOp agg_daily_by_category {
        type: Aggregate
        input: calculate_kpis.output
        
        group_by: { 
            order_date, product_category, product_subcategory, 
            product_line, customer_type 
        }
        
        aggregates: {
            order_count: COUNT(*),
            total_revenue: SUM(gross_revenue),
            total_margin: SUM(product_margin),
            avg_margin_pct: AVG(margin_percentage),
            distinct_customers: COUNT(DISTINCT customer_id),
            distinct_products: COUNT(DISTINCT product_id),
            avg_quality_score: AVG(transaction_quality_score)
        }
        
        order_by: total_revenue DESC
    }
    
    // Daily aggregation by geography
    component AggregateOp agg_daily_by_geography {
        type: Aggregate
        input: calculate_kpis.output
        
        group_by: { order_date, customer_country }
        
        aggregates: {
            order_count: COUNT(*),
            total_revenue: SUM(gross_revenue),
            total_margin: SUM(product_margin),
            distinct_customers: COUNT(DISTINCT customer_id),
            revenue_by_segment: (
                CASE WHEN customer_segment = 'GOLD' 
                THEN SUM(gross_revenue) ELSE 0 END
            ),
            avg_transaction_value: AVG(order_amount)
        }
    }
    
    // Monthly aggregation (fact table level)
    component AggregateOp agg_monthly_summary {
        type: Aggregate
        input: calculate_kpis.output
        
        group_by: { year_number, month_number, quarter_number }
        
        aggregates: {
            total_orders: COUNT(*),
            total_revenue: SUM(gross_revenue),
            total_margin: SUM(product_margin),
            total_customers: COUNT(DISTINCT customer_id),
            total_products: COUNT(DISTINCT product_id),
            total_categories: COUNT(DISTINCT product_category),
            avg_margin_percentage: AVG(margin_percentage),
            revenue_per_customer: SUM(gross_revenue) / COUNT(DISTINCT customer_id),
            high_value_txns: COUNT(CASE WHEN transaction_type = 'HIGH_VALUE_TRANSACTION' THEN 1 END),
            peak_period_revenue: SUM(CASE WHEN is_peak_period = 'YES' THEN gross_revenue ELSE 0 END),
            weekend_revenue: SUM(CASE WHEN is_weekend_sale = 'Y' THEN gross_revenue ELSE 0 END)
        }
    }
    
    // ============================================================================
    // Section 5: Trend Analysis & Running Totals
    // ============================================================================
    
    component DerivationOp calculate_running_totals {
        type: Derivation
        input: agg_monthly_summary.output
        
        derivations: {
            // Running totals (window functions)
            ytd_revenue: SUM(total_revenue) 
                        OVER (PARTITION BY year_number 
                              ORDER BY month_number 
                              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
            
            qtd_revenue: SUM(total_revenue) 
                        OVER (PARTITION BY year_number, quarter_number
                              ORDER BY month_number 
                              ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW),
            
            // Month-over-month growth
            prior_month_revenue: LAG(total_revenue) 
                                OVER (ORDER BY year_number, month_number),
            
            mom_revenue_growth: ((total_revenue - prior_month_revenue) / 
                                prior_month_revenue * 100),
            
            // Year-over-year comparison
            yoy_revenue_growth: ((total_revenue - 
                                 LAG(total_revenue, 12) 
                                 OVER (ORDER BY year_number, month_number)) / 
                                LAG(total_revenue, 12) 
                                OVER (ORDER BY year_number, month_number) * 100),
            
            // Average monthly growth trend
            avg_growth_3m: AVG(mom_revenue_growth) 
                          OVER (ORDER BY year_number, month_number 
                                ROWS BETWEEN 3 PRECEDING AND CURRENT ROW),
            
            // Rank by revenue
            revenue_rank_monthly: RANK() 
                                 OVER (PARTITION BY year_number 
                                       ORDER BY total_revenue DESC)
        }
        
        output_extends_input: true
    }
    
    // ============================================================================
    // Section 6: Data Quality Checks
    // ============================================================================
    
    component AggregateOp data_quality_checks {
        type: Aggregate
        input: calculate_kpis.output
        
        aggregates: {
            total_record_count: COUNT(*),
            valid_records: COUNT(CASE WHEN is_valid_transaction = 1 THEN 1 END),
            invalid_records: COUNT(CASE WHEN is_valid_transaction = 0 THEN 1 END),
            null_product_count: COUNT(CASE WHEN product_id IS NULL THEN 1 END),
            null_customer_count: COUNT(CASE WHEN customer_id IS NULL THEN 1 END),
            zero_amount_count: COUNT(CASE WHEN order_amount = 0 THEN 1 END),
            negative_margin_count: COUNT(CASE WHEN product_margin < 0 THEN 1 END),
            avg_quality_score: AVG(transaction_quality_score),
            min_quality_score: MIN(transaction_quality_score),
            max_quality_score: MAX(transaction_quality_score)
        }
    }
    
    // ============================================================================
    // Section 7: Output to Data Warehouse
    // ============================================================================
    
    component FileOutput daily_customer_sales {
        type: FileWriter
        input: agg_daily_by_customer.output
        
        file_path: "${DATA_WAREHOUSE}/daily_customer_sales/sale_date=${order_date}/"
        file_format: PARQUET
        compression: SNAPPY
        partition_by: order_date
        
        create_index: true
        index_columns: [customer_id, order_date]
    }
    
    component FileOutput daily_category_sales {
        type: FileWriter
        input: agg_daily_by_category.output
        
        file_path: "${DATA_WAREHOUSE}/daily_category_sales/sale_date=${order_date}/"
        file_format: PARQUET
        compression: SNAPPY
    }
    
    component FileOutput daily_geo_sales {
        type: FileWriter
        input: agg_daily_by_geography.output
        
        file_path: "${DATA_WAREHOUSE}/daily_geo_sales/sale_date=${order_date}/"
        file_format: PARQUET
        compression: SNAPPY
    }
    
    component FileOutput monthly_summary {
        type: FileWriter
        input: calculate_running_totals.output
        
        file_path: "${DATA_WAREHOUSE}/monthly_summary/year=${year_number}/"
        file_format: PARQUET
        compression: SNAPPY
        partition_by: [year_number, quarter_number]
    }
    
    component FileOutput quality_report {
        type: FileWriter
        input: data_quality_checks.output
        
        file_path: "${REPORTS_DIR}/sales_quality_report_${RUN_DATE}.txt"
        file_format: DELIMITED
        delimiter: "|"
    }
    
    component FileOutput log_file {
        type: FileWriter
        input: NULL
        
        file_path: "${LOG_DIR}/daily_sales_aggregation_${RUN_DATE}.log"
        
        logging: {
            log_level: INFO,
            log_format: "TIMESTAMP | COMPONENT | MESSAGE | STATUS"
        }
    }
    
}

config {
    performance: {
        parallel_degree: 32,
        buffer_size_mb: 2048,
        sort_method: DISK,
        distributed_sort: true,
        compression: SNAPPY
    }
    
    resources: {
        max_memory_mb: 32768,  // 32GB
        max_cpu_cores: 32,
        temp_spool_gb: 1000,
        estimated_runtime_min: 120
    }
    
    environment: {
        DATA_PROCESSED: "/data/processed",
        DATA_REFERENCE: "/data/reference",
        DATA_WAREHOUSE: "/data/warehouse",
        REPORTS_DIR: "/data/reports",
        LOG_DIR: "/data/logs",
        PROCESS_DATE: "${CURRENT_DATE}",
        RUN_DATE: "${CURRENT_TIMESTAMP}"
    }
    
    error_handling: {
        on_failure: "ABORT_AND_NOTIFY",
        notification_recipients: ["data-eng-team@company.com"],
        retry_count: 2
    }
}
