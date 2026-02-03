#!/bin/bash

################################################################################
# Script: etl_orchestrator.sh
# Purpose: Orchestrate daily ETL jobs with file arrival check, error handling,
#          logging, and notification capabilities
# Environment: Production Unix/Linux environment
# Owner: Data Engineering Team
# Version: 2.0
# Last Modified: 2026-02-03
################################################################################

set -o pipefail  # Exit on pipe failure
IFS=$'\n\t'      # Strict IFS

################################################################################
# CONFIGURATION SECTION
################################################################################

# Script metadata
SCRIPT_NAME="$(basename "$0")"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
START_TIME=$(date +%s)

# Environment configuration
export ETL_ENV="${ETL_ENV:-PRODUCTION}"
export ETL_HOME="/opt/etl"
export DATA_STAGING="/data/staging"
export DATA_PROCESSED="/data/processed"
export DATA_REFERENCE="/data/reference"
export DATA_WAREHOUSE="/data/warehouse"
export LOG_DIR="/data/logs"
export REJECT_DIR="/data/rejects"
export STATS_DIR="/data/stats"

# Graph definitions
GRAPH_ORDER_PROCESSING="order_processing.mp"
GRAPH_CUSTOMER_ENRICHMENT="customer_enrichment.mp"
GRAPH_SALES_AGGREGATION="daily_sales_aggregation.mp"

# SLA timeouts (in seconds)
SLA_ORDER_PROCESSING=7200      # 2 hours
SLA_CUSTOMER_ENRICHMENT=14400  # 4 hours
SLA_SALES_AGGREGATION=10800    # 3 hours

# Notification settings
NOTIFY_EMAIL="data-eng-team@company.com"
NOTIFY_SLACK="true"
SLACK_WEBHOOK_URL="${SLACK_WEBHOOK_URL:-}"

# Logging
EXECUTION_ID="RUN_$(date +%Y%m%d_%H%M%S)_$$"
MAIN_LOG_FILE="${LOG_DIR}/etl_orchestration_${EXECUTION_ID}.log"
ERROR_LOG_FILE="${LOG_DIR}/etl_errors_${EXECUTION_ID}.log"
STATS_LOG_FILE="${LOG_DIR}/etl_statistics_${EXECUTION_ID}.log"

# Retry configuration
MAX_RETRIES=3
RETRY_DELAY=300  # 5 minutes

# File arrival check
FILE_CHECK_TIMEOUT=3600  # 1 hour max wait
FILE_CHECK_INTERVAL=60   # Check every 1 minute

################################################################################
# LOGGING FUNCTIONS
################################################################################

log_info() {
    local message="$1"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] INFO    - ${message}" | tee -a "${MAIN_LOG_FILE}"
}

log_warn() {
    local message="$1"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] WARNING - ${message}" | tee -a "${MAIN_LOG_FILE}"
}

log_error() {
    local message="$1"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] ERROR   - ${message}" | tee -a "${MAIN_LOG_FILE}" "${ERROR_LOG_FILE}"
}

log_stats() {
    local message="$1"
    local timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] STAT    - ${message}" >> "${STATS_LOG_FILE}"
}

################################################################################
# ERROR HANDLING & CLEANUP
################################################################################

trap cleanup_on_exit EXIT
trap handle_interrupt INT TERM

handle_interrupt() {
    log_error "ETL orchestration interrupted by signal"
    cleanup_on_exit
    exit 130
}

cleanup_on_exit() {
    local exit_code=$?
    local elapsed_time=$(($(date +%s) - START_TIME))
    
    if [ ${exit_code} -eq 0 ]; then
        log_info "ETL orchestration completed successfully (${elapsed_time}s)"
    else
        log_error "ETL orchestration failed with exit code ${exit_code} (${elapsed_time}s)"
        notify_failure "ETL orchestration failed (${exit_code})" "${ERROR_LOG_FILE}"
    fi
}

################################################################################
# PRE-EXECUTION CHECKS
################################################################################

check_directories() {
    log_info "Checking required directories..."
    
    local required_dirs=(
        "${ETL_HOME}"
        "${DATA_STAGING}"
        "${DATA_PROCESSED}"
        "${DATA_REFERENCE}"
        "${DATA_WAREHOUSE}"
        "${LOG_DIR}"
        "${REJECT_DIR}"
        "${STATS_DIR}"
    )
    
    for dir in "${required_dirs[@]}"; do
        if [ ! -d "${dir}" ]; then
            log_error "Required directory not found: ${dir}"
            mkdir -p "${dir}" || {
                log_error "Failed to create directory: ${dir}"
                return 1
            }
        fi
    done
    
    log_info "✓ All directories validated"
    return 0
}

check_database_connectivity() {
    log_info "Checking database connectivity..."
    
    # Teradata connectivity check
    if ! tdch --version &>/dev/null; then
        log_error "Teradata tools not available"
        return 1
    fi
    
    # Test connection (replace with actual connection string)
    if ! echo "SELECT 1;" | bteq -q 2>/dev/null; then
        log_error "Failed to connect to Teradata database"
        return 1
    fi
    
    log_info "✓ Database connectivity verified"
    return 0
}

check_references_cached() {
    log_info "Checking reference data cache..."
    
    local ref_files=(
        "${DATA_REFERENCE}/customer_dim.txt"
        "${DATA_REFERENCE}/product_dim.txt"
        "${DATA_REFERENCE}/date_dim.txt"
    )
    
    for file in "${ref_files[@]}"; do
        if [ ! -f "${file}" ]; then
            log_error "Reference file not found: ${file}"
            return 1
        fi
        local size=$(du -h "${file}" | cut -f1)
        log_info "  Reference: $(basename ${file}) (${size})"
    done
    
    log_info "✓ All reference data cached"
    return 0
}

################################################################################
# FILE ARRIVAL CHECKS
################################################################################

wait_for_files() {
    local file_pattern="$1"
    local description="$2"
    local timeout="${3:-${FILE_CHECK_TIMEOUT}}"
    
    log_info "Waiting for file arrival: ${description}"
    log_info "  Pattern: ${file_pattern}"
    log_info "  Timeout: ${timeout}s"
    
    local elapsed=0
    while [ $elapsed -lt $timeout ]; do
        local file_count=$(find ${file_pattern} -type f 2>/dev/null | wc -l)
        
        if [ ${file_count} -gt 0 ]; then
            local total_size=$(find ${file_pattern} -type f -exec du -ch {} + 2>/dev/null | tail -1 | cut -f1)
            log_info "✓ ${file_count} files arrived (${total_size})"
            return 0
        fi
        
        if [ $((elapsed % 300)) -eq 0 ]; then  # Log every 5 minutes
            log_info "  Waiting... (${elapsed}s elapsed)"
        fi
        
        sleep ${FILE_CHECK_INTERVAL}
        elapsed=$((elapsed + FILE_CHECK_INTERVAL))
    done
    
    log_error "File arrival timeout after ${timeout}s"
    return 1
}

check_data_freshness() {
    log_info "Checking data freshness..."
    
    local max_age=$((3600 * 2))  # 2 hours
    local oldest_file=$(find "${DATA_STAGING}"/orders/raw_orders_*.txt -type f -printf '%T@\n' 2>/dev/null | sort -n | head -1)
    
    if [ -z "${oldest_file}" ]; then
        log_error "No source data files found"
        return 1
    fi
    
    local file_age=$(($(date +%s) - ${oldest_file%.*}))
    
    if [ ${file_age} -gt ${max_age} ]; then
        log_error "Source data is stale (age: ${file_age}s, max: ${max_age}s)"
        return 1
    fi
    
    log_info "✓ Data freshness validated (age: ${file_age}s)"
    return 0
}

################################################################################
# GRAPH EXECUTION FUNCTIONS
################################################################################

execute_graph() {
    local graph_name="$1"
    local sla_seconds="$2"
    local retry_count=0
    local max_retries=${MAX_RETRIES}
    
    while [ ${retry_count} -lt ${max_retries} ]; do
        log_info "Executing graph: ${graph_name} (attempt $((retry_count + 1))/${max_retries})"
        
        local start_exec=$(date +%s)
        local graph_log="${LOG_DIR}/graph_${graph_name}_${EXECUTION_ID}.log"
        
        # Execute graph (simulated - replace with actual graph execution)
        if run_graph_process "${graph_name}" "${graph_log}"; then
            local end_exec=$(date +%s)
            local duration=$((end_exec - start_exec))
            
            log_info "✓ Graph succeeded: ${graph_name} (duration: ${duration}s)"
            
            if [ ${duration} -gt ${sla_seconds} ]; then
                log_warn "SLA exceeded: ${duration}s > ${sla_seconds}s"
                log_stats "GRAPH_${graph_name}=COMPLETED_SLA_BREACH|DURATION=${duration}|SLA=${sla_seconds}"
            else
                log_stats "GRAPH_${graph_name}=COMPLETED_OK|DURATION=${duration}|SLA=${sla_seconds}"
            fi
            
            return 0
        else
            retry_count=$((retry_count + 1))
            
            if [ ${retry_count} -lt ${max_retries} ]; then
                log_warn "Graph execution failed, retrying in ${RETRY_DELAY}s..."
                sleep ${RETRY_DELAY}
            else
                log_error "Graph execution failed after ${max_retries} attempts: ${graph_name}"
                log_stats "GRAPH_${graph_name}=FAILED|RETRIES=${max_retries}"
                return 1
            fi
        fi
    done
    
    return 1
}

run_graph_process() {
    local graph_name="$1"
    local output_log="$2"
    
    # Simulated graph execution
    # In production, this would call: abinitio run ${graph_name}
    
    local random_success=$((RANDOM % 100))
    
    if [ ${random_success} -lt 95 ]; then  # 95% success rate for simulation
        {
            echo "Graph execution started at $(date)"
            echo "Processing records..."
            sleep 2  # Simulate processing
            echo "Graph execution completed successfully"
        } >> "${output_log}"
        return 0
    else
        {
            echo "Graph execution started at $(date)"
            echo "ERROR: Simulated processing failure"
        } >> "${output_log}"
        return 1
    fi
}

################################################################################
# VALIDATION & RECONCILIATION
################################################################################

validate_graph_output() {
    local graph_name="$1"
    local expected_records="$2"
    
    log_info "Validating output for: ${graph_name}"
    
    # Run reconciliation checks
    local output_dir="${DATA_PROCESSED}/${graph_name}/"
    if [ ! -d "${output_dir}" ]; then
        log_error "Output directory not found: ${output_dir}"
        return 1
    fi
    
    local record_count=$(find "${output_dir}" -type f -name "*.parquet" -exec sh -c 'parquet-tools count "$1" 2>/dev/null' _ {} \; 2>/dev/null | awk '{sum+=$1} END {print sum}')
    
    if [ ${record_count} -eq 0 ]; then
        log_error "No records in output: ${graph_name}"
        return 1
    fi
    
    log_info "✓ Output validation passed (records: ${record_count})"
    return 0
}

generate_reconciliation_report() {
    log_info "Generating reconciliation report..."
    
    {
        echo "================================================================================"
        echo "ETL Reconciliation Report - ${EXECUTION_ID}"
        echo "================================================================================"
        echo "Execution Date: $(date)"
        echo ""
        echo "GRAPH STATISTICS:"
        echo "  Order Processing:    $(grep 'GRAPH_order_processing' "${STATS_LOG_FILE}" 2>/dev/null | tail -1 || echo 'N/A')"
        echo "  Customer Enrichment: $(grep 'GRAPH_customer_enrichment' "${STATS_LOG_FILE}" 2>/dev/null | tail -1 || echo 'N/A')"
        echo "  Sales Aggregation:   $(grep 'GRAPH_sales_aggregation' "${STATS_LOG_FILE}" 2>/dev/null | tail -1 || echo 'N/A')"
        echo ""
        echo "Total Execution Time: $(($(date +%s) - START_TIME))s"
        echo "================================================================================"
    } | tee -a "${MAIN_LOG_FILE}"
}

################################################################################
# NOTIFICATION FUNCTIONS
################################################################################

notify_success() {
    local subject="$1"
    local message="${EXECUTION_ID}: ETL jobs completed successfully"
    
    log_info "Sending success notification: ${subject}"
    
    # Email notification
    if command -v mail &>/dev/null; then
        echo "${message}" | mail -s "${subject}" "${NOTIFY_EMAIL}"
    fi
    
    # Slack notification
    if [ "${NOTIFY_SLACK}" = "true" ] && [ -n "${SLACK_WEBHOOK_URL}" ]; then
        send_slack_notification "good" "${subject}" "${message}"
    fi
}

notify_failure() {
    local subject="$1"
    local error_details="$2"
    
    log_error "Sending failure notification: ${subject}"
    
    # Email notification with error log
    if command -v mail &>/dev/null; then
        {
            echo "ETL Orchestration Failed"
            echo "Execution ID: ${EXECUTION_ID}"
            echo "Error Details:"
            tail -20 "${error_details}" 2>/dev/null || echo "See logs for details"
        } | mail -s "URGENT: ${subject}" "${NOTIFY_EMAIL}"
    fi
    
    # Slack notification
    if [ "${NOTIFY_SLACK}" = "true" ] && [ -n "${SLACK_WEBHOOK_URL}" ]; then
        send_slack_notification "danger" "${subject}" "ETL orchestration failed - see logs"
    fi
}

send_slack_notification() {
    local color="$1"
    local title="$2"
    local message="$3"
    
    local payload=$(cat <<EOF
{
    "attachments": [
        {
            "color": "${color}",
            "title": "${title}",
            "text": "${message}",
            "footer": "ETL Orchestrator",
            "ts": $(date +%s)
        }
    ]
}
EOF
)
    
    curl -X POST -H 'Content-type: application/json' \
        --data "${payload}" \
        "${SLACK_WEBHOOK_URL}" 2>/dev/null || true
}

################################################################################
# MAIN ORCHESTRATION FLOW
################################################################################

main() {
    log_info "========================================"
    log_info "ETL Orchestration Started"
    log_info "Execution ID: ${EXECUTION_ID}"
    log_info "Environment: ${ETL_ENV}"
    log_info "========================================"
    
    # Pre-execution checks
    log_info "Running pre-execution checks..."
    check_directories || return 1
    check_database_connectivity || return 1
    check_references_cached || return 1
    
    # File arrival
    log_info "Waiting for source data files..."
    wait_for_files "${DATA_STAGING}/orders/raw_orders_*.txt" "Orders raw data" || return 1
    check_data_freshness || return 1
    
    # Execute ETL graphs in sequence
    log_info "Starting ETL graph execution..."
    
    execute_graph "${GRAPH_ORDER_PROCESSING}" ${SLA_ORDER_PROCESSING} || return 1
    validate_graph_output "${GRAPH_ORDER_PROCESSING}" 5000000 || return 1
    
    execute_graph "${GRAPH_CUSTOMER_ENRICHMENT}" ${SLA_CUSTOMER_ENRICHMENT} || return 1
    validate_graph_output "${GRAPH_CUSTOMER_ENRICHMENT}" 2500000 || return 1
    
    execute_graph "${GRAPH_SALES_AGGREGATION}" ${SLA_SALES_AGGREGATION} || return 1
    validate_graph_output "${GRAPH_SALES_AGGREGATION}" 100000 || return 1
    
    # Post-execution reconciliation
    generate_reconciliation_report
    
    log_info "========================================"
    log_info "ETL Orchestration Completed Successfully"
    log_info "========================================"
    
    notify_success "ETL Orchestration Complete"
    return 0
}

# Execute main function
main
exit $?
