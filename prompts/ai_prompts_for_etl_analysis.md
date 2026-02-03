# Reusable AI Prompts for Data Engineering Tasks

## 1. ETL OPTIMIZATION ANALYSIS PROMPT

```
TASK: Analyze ETL Performance and Recommend Optimizations

CONTEXT:
- Job Name: {JOB_NAME}
- Current Duration: {DURATION}
- SLA Target: {SLA_SECONDS}
- Input Records: {INPUT_COUNT}
- Output Records: {OUTPUT_COUNT}
- Memory Used: {MEMORY_MB}MB
- CPU Utilization: {CPU_PERCENT}%
- Components: {COMPONENT_LIST}
- Component Timings: {TIMING_DETAILS}

ANALYSIS FRAMEWORK:
1. Identify bottleneck component (longest execution time)
2. Analyze component type (Input, Filter, Join, Aggregate, Output)
3. Compare actual vs expected performance
4. Categorize issue: Algorithm, Data Distribution, Resource Constraint
5. Recommend specific optimization

OUTPUT FORMAT:
[BOTTLENECK]
Component: {NAME}
Current Time: {TIME}
Expected Time: {EXPECTED}
Variance: {PERCENT}%

[ROOT CAUSE]
Category: {ALGORITHM | DATA_SKEW | MEMORY | I_O | NETWORK}
Description: {DETAILED_ANALYSIS}

[OPTIMIZATION RECOMMENDATIONS]
1. {OPTION_A} - Impact: {TIME_SAVED}, Effort: {EFFORT_LEVEL}, Risk: {RISK_LEVEL}
2. {OPTION_B} - Impact: {TIME_SAVED}, Effort: {EFFORT_LEVEL}, Risk: {RISK_LEVEL}
3. {OPTION_C} - Impact: {TIME_SAVED}, Effort: {EFFORT_LEVEL}, Risk: {RISK_LEVEL}

[PRIORITY RANKING]
Best for Speed: {OPTION_1} (estimated {TIME_SAVED_PERCENT}% improvement)
Best for Cost: {OPTION_2}
Best for Reliability: {OPTION_3}

[IMPLEMENTATION ROADMAP]
- Immediate (1 day): {ACTION_A}
- Short-term (1 week): {ACTION_B}
- Long-term (1 month): {ACTION_C}
```

---

## 2. ROOT CAUSE ANALYSIS (RCA) PROMPT

```
TASK: Root Cause Analysis for ETL Job Failure

INCIDENT DATA:
- Job ID: {JOB_ID}
- Job Name: {JOB_NAME}
- Start Time: {START_TIME}
- Failure Time: {FAILURE_TIME}
- Duration to Failure: {DURATION}
- Exit Code: {EXIT_CODE}
- Error Message: {ERROR_MESSAGE}
- Last Successful Component: {LAST_COMPONENT}
- Failed Component: {FAILED_COMPONENT}

AVAILABLE LOGS:
- Main Log: {LOG_EXCERPT_1}
- Error Stack: {LOG_EXCERPT_2}
- Resource Metrics: {METRICS}
- Previous Run Stats: {BASELINE}

ANALYSIS STRUCTURE:

[SYMPTOM SUMMARY]
What: {WHAT_FAILED}
When: {WHEN_FAILED}
Impact: {BUSINESS_IMPACT}
Severity: {CRITICAL | HIGH | MEDIUM | LOW}

[TIMELINE RECONSTRUCTION]
{TIME1}: {EVENT1}
{TIME2}: {EVENT2}
... [hourly timeline leading to failure]

[ROOT CAUSE ANALYSIS (5 WHYS)]
1. Why did {SYMPTOM}?
   Because: {REASON_1}

2. Why {REASON_1}?
   Because: {REASON_2}

3. Why {REASON_2}?
   Because: {REASON_3}

4. Why {REASON_3}?
   Because: {REASON_4}

5. Why {REASON_4}?
   Because: {ROOT_CAUSE}

[CONTRIBUTING FACTORS]
- Factor 1: {DESCRIPTION} - Severity: {HIGH | MEDIUM | LOW}
- Factor 2: {DESCRIPTION}
- Factor 3: {DESCRIPTION}

[CATEGORIZATION]
Primary Type: {DATA_QUALITY | PERFORMANCE | INTEGRATION | INFRASTRUCTURE | LOGIC}
Subcategory: {SPECIFIC_CATEGORY}
Recurrence: {FIRST_TIME | RECURRING | PATTERN}

[IMMEDIATE ACTIONS]
Action 1: {ACTION} - Owner: {OWNER} - ETA: {TIME}
Action 2: {ACTION} - Owner: {OWNER} - ETA: {TIME}

[PREVENTIVE MEASURES]
Short-term (Week 1):
  - {MEASURE_1}
  - {MEASURE_2}

Long-term (Month 1):
  - {MEASURE_3}
  - {MEASURE_4}

[MONITORING ENHANCEMENTS]
- Add alert: {CONDITION} if {THRESHOLD}
- Add metric: Track {METRIC_NAME}
- Increase sampling: {AREA}

[KNOWLEDGE BASE UPDATE]
Add to runbook: {FAILURE_PATTERN}
Severity level: {LEVEL}
Resolution time estimate: {TIME}
Prevention checklist: {ITEMS}
```

---

## 3. DATA QUALITY ANALYSIS PROMPT

```
TASK: Comprehensive Data Quality Assessment

DATA CHARACTERISTICS:
- Table: {TABLE_NAME}
- Record Count: {TOTAL_RECORDS}
- Column Count: {COLUMN_COUNT}
- Data Volume: {SIZE_GB}
- Last Updated: {UPDATE_TIME}
- Source Systems: {SOURCES}

QUALITY METRICS PROVIDED:
- Null Rate by Column: {NULLS_BY_COLUMN}
- Duplicate Rate: {DUP_RATE}
- Referential Integrity: {REF_INTEGRITY_RATE}
- Data Freshness: {STALENESS_DAYS}
- Schema Validation: {SCHEMA_MATCH_RATE}
- Business Rule Compliance: {COMPLIANCE_RATE}

QUALITY ASSESSMENT OUTPUT:

[OVERALL DATA QUALITY SCORE]
Score: {SCORE}/100
Trend: {UP | DOWN | STABLE}
Status: {EXCELLENT | GOOD | ACCEPTABLE | POOR | CRITICAL}
Last 7-day trend: {TREND_CHART}

[DIMENSION-BY-DIMENSION ANALYSIS]

Accuracy: {SCORE}
  - Schema validation: {RATE}%
  - Data type matching: {RATE}%
  - Format compliance: {RATE}%
  Findings: {KEY_FINDINGS}

Completeness: {SCORE}
  - Overall completeness: {RATE}%
  - Required fields null: {RATE}%
  - By-column completeness: {TOP_3_PROBLEMS}
  Findings: {KEY_FINDINGS}

Timeliness: {SCORE}
  - Data age: {DAYS} days
  - Update frequency: {FREQUENCY}
  - SLA compliance: {RATE}%
  Findings: {KEY_FINDINGS}

Consistency: {SCORE}
  - Duplicate rate: {RATE}%
  - Referential integrity: {RATE}%
  - Cross-table consistency: {RATE}%
  Findings: {KEY_FINDINGS}

Validity: {SCORE}
  - Business rule compliance: {RATE}%
  - Range validation: {RATE}%
  - Pattern matching: {RATE}%
  Findings: {KEY_FINDINGS}

[CRITICAL ISSUES]
Issue 1: {ISSUE_DESCRIPTION}
  - Severity: {CRITICAL | HIGH | MEDIUM}
  - Records affected: {COUNT} ({PERCENT}%)
  - Root cause: {CAUSE}
  - Remediation: {ACTION}
  - ETA: {TIMEFRAME}

[RISK ASSESSMENT]
Risk to Business: {RISK_LEVEL}
- Downstream impact: {IMPACT_AREA}
- Financial impact: ${AMOUNT}
- Customer-facing impact: {YES | NO}

[RECOMMENDATIONS PRIORITIZED]
1. {ACTION_1} (Impact: {IMPACT}, Effort: {EFFORT}, ROI: {ROI})
   Rationale: {RATIONALE}
   Owner: {OWNER}
   Timeline: {TIMELINE}

2. {ACTION_2} (Impact: {IMPACT}, Effort: {EFFORT}, ROI: {ROI})

[LONG-TERM QUALITY PROGRAM]
- Automated testing framework
- SLA definition by table/field
- Data quality dashboard
- Anomaly detection model
```

---

## 4. DOCUMENTATION GENERATION PROMPT

```
TASK: Generate Technical Documentation for Data Pipeline

PIPELINE METADATA:
- Pipeline Name: {NAME}
- Owner: {OWNER}
- SLA: {SLA}
- Created Date: {DATE}
- Last Modified: {DATE}
- Status: {PRODUCTION | STAGING | DEV}

COMPONENTS IN PIPELINE:
- Input: {SOURCES}
- Transformations: {TRANSFORMS}
- Joins: {JOIN_SPECS}
- Aggregations: {AGG_SPECS}
- Output: {TARGETS}

GENERATED DOCUMENTATION:

## {PIPELINE_NAME} - Technical Specification

### Overview
{ONE_SENTENCE_DESCRIPTION}

**Purpose:** {BUSINESS_PURPOSE}
**Owner:** {OWNER}
**SLA:** {SLA}
**Data Classification:** {CLASSIFICATION}

### Data Flow Architecture
```
{SOURCE_1} ──┐
{SOURCE_2} ──┼─→ [VALIDATION] → [JOIN] → [AGGREGATION] → [OUTPUT_1]
{SOURCE_3} ──┤                                            └─→ [OUTPUT_2]
             └─→ [QUALITY_CHECK]
```

### Component Details

#### Input: {SOURCE_NAME}
- File Location: {PATH}
- Record Format: {FORMAT}
- Expected Volume: {COUNT} records/day
- Arrival SLA: {TIME}
- Data Age: {AGE}

#### Processing: {COMPONENT_NAME}
- Type: {TYPE}
- Logic: {DESCRIPTION}
- Input Records: {COUNT}
- Output Records: {COUNT}
- Transformation Type: {SIMPLE | COMPLEX}

#### Output: {TARGET_NAME}
- Table: {TABLE_NAME}
- Grain: {GRAIN}
- Partitioning: {PARTITION_STRATEGY}
- Records: {COUNT}
- Update Frequency: {FREQUENCY}

### Column-Level Lineage

{COLUMN_1}
├─ Source: {SOURCE}
├─ Transformations: {TRANS_1} → {TRANS_2}
├─ Used By: {DOWNSTREAM_1}, {DOWNSTREAM_2}
└─ Dependencies: {DEP_1}, {DEP_2}

### Data Quality Rules
- Rule 1: {CONDITION} → {ACTION}
- Rule 2: {CONDITION} → {ACTION}

### Performance Characteristics
- Expected Duration: {TIME}
- Resource Requirements: {RESOURCE_SPEC}
- Scalability: {SCALABILITY_NOTES}

### SLA Definition
- Target: {SLA_HOURS} hours
- Warning: {WARN_HOURS} hours
- Critical: {CRIT_HOURS} hours
- Escalation: {ESCALATION_PATH}

### Failure Modes
1. {FAILURE_MODE}: {SYMPTOMS} → {MITIGATION}
2. {FAILURE_MODE}: {SYMPTOMS} → {MITIGATION}

### Monitoring & Alerts
- Alert 1: {CONDITION} → {ACTION}
- Alert 2: {CONDITION} → {ACTION}

### Dependencies
- Upstream: {DEPENDENCY_1}, {DEPENDENCY_2}
- Downstream: {DEPENDENCY_3}, {DEPENDENCY_4}
- Reference Data: {REF_1}, {REF_2}

### Troubleshooting Guide
| Issue | Symptoms | Resolution |
|-------|----------|-----------|
| {ISSUE_1} | {SYM} | {RES} |
| {ISSUE_2} | {SYM} | {RES} |

### Change History
- {DATE}: {CHANGE}
- {DATE}: {CHANGE}

### Contact & Escalation
- Primary Owner: {NAME} ({EMAIL})
- Secondary: {NAME} ({EMAIL})
- Escalation: {NAME} ({EMAIL})
```

---

## 5. IMPACT ANALYSIS PROMPT

```
TASK: Assess Impact of Proposed Change

PROPOSED CHANGE:
- Type: {SCHEMA_CHANGE | LOGIC_CHANGE | SCHEDULE_CHANGE | RESOURCE_CHANGE}
- Component: {COMPONENT}
- Change Description: {DESCRIPTION}
- Rationale: {WHY}
- Proposed By: {PERSON}
- Requested Date: {DATE}

IMPACT ANALYSIS OUTPUT:

[AFFECTED SYSTEMS]
Direct Impact:
  - System 1: {SYSTEM} - Likelihood: {HIGH | MEDIUM | LOW}
  - System 2: {SYSTEM}

Indirect Impact (Downstream):
  - Pipeline 1: {PIPELINE}
  - Pipeline 2: {PIPELINE}

[RISK ASSESSMENT]

Technical Risk: {HIGH | MEDIUM | LOW}
  - Breaking changes: {YES | NO}
  - Backward compatibility: {COMPATIBLE | PARTIAL | INCOMPATIBLE}
  - Rollback feasibility: {EASY | MODERATE | DIFFICULT}

Business Risk: {HIGH | MEDIUM | LOW}
  - Revenue impact: {POTENTIAL_IMPACT}
  - Data quality impact: {POTENTIAL_IMPACT}
  - SLA impact: {POTENTIAL_IMPACT}
  - Customer-facing impact: {YES | NO}

[AFFECTED STAKEHOLDERS]
- Data Engineering: {IMPACT}
- Analytics Team: {IMPACT}
- Product Team: {IMPACT}
- Finance: {IMPACT}

[MIGRATION PLAN]

Phase 1 (Pre-Change):
  - Action 1: {ACTION} - Duration: {TIME}
  - Action 2: {ACTION} - Duration: {TIME}

Phase 2 (Change):
  - Action 1: {ACTION} - Duration: {TIME}
  - Validation: {VALIDATION_STEPS}

Phase 3 (Post-Change):
  - Monitoring: {METRICS_TO_TRACK}
  - Rollback Readiness: {STEPS}

[APPROVAL CHECKLIST]
- [ ] Security review passed
- [ ] Backward compatibility verified
- [ ] Performance impact tested
- [ ] Documentation updated
- [ ] Stakeholder approval obtained
- [ ] Rollback plan documented

[RECOMMENDATION]
Status: {APPROVED | CONDITIONAL | REJECTED}
Conditions: {IF_CONDITIONAL}
Recommended Timeline: {TIMELINE}
Next Steps: {STEPS}
```

---

## 6. DATA LINEAGE DISCOVERY PROMPT

```
TASK: Trace Complete Data Lineage for Analysis

STARTING POINT:
- Table/Column: {TABLE}.{COLUMN}
- Query Context: {QUERY_PURPOSE}

LINEAGE TRACE OUTPUT:

### Complete Lineage Map

UPSTREAM (Where data comes from):
├─ Level 3 (Source Systems)
│  ├─ System 1: {SYSTEM}
│  │  └─ Field: {SOURCE_FIELD} - Table: {TABLE}
│  └─ System 2: {SYSTEM}
│
├─ Level 2 (ETL Transformations)
│  ├─ Graph/Job: {TRANSFORM}
│  │  ├─ Operation: {OP_TYPE}
│  │  ├─ Logic: {LOGIC}
│  │  └─ Grain Change: {GRAIN_CHANGE}
│  └─ Graph/Job: {TRANSFORM}
│
└─ Level 1 (Intermediate Tables)
   ├─ Table: {TABLE}
   └─ Table: {TABLE}

### Column Transformations
{COLUMN} = {EXPRESSION}
  ├─ Input Column 1: {SOURCE_COL} from {SOURCE_TABLE}
  ├─ Input Column 2: {SOURCE_COL} from {SOURCE_TABLE}
  └─ Logic: {TRANSFORMATION_LOGIC}

### Data Quality Journey
Source Quality: {INITIAL_QUALITY}
├─ After Validation: {QUALITY_AFTER_VALIDATION}
├─ After Enrichment: {QUALITY_AFTER_ENRICHMENT}
├─ After Deduplication: {QUALITY_AFTER_DEDUP}
└─ Final Quality: {FINAL_QUALITY}

### DOWNSTREAM (Where data goes):
├─ Direct Consumers:
│  ├─ Report: {REPORT_NAME}
│  ├─ Dashboard: {DASHBOARD_NAME}
│  └─ Analysis: {ANALYSIS_NAME}
│
└─ Indirect Consumers (via other tables):
   ├─ Table: {TABLE}
   │  └─ Used by: {CONSUMER}
   └─ Table: {TABLE}

### Change Impact Analysis
If {COLUMN} changes:
  - {REPORT_1}: Impact level {HIGH | MEDIUM | LOW}
  - {REPORT_2}: Impact level {HIGH | MEDIUM | LOW}
  - {DASHBOARD_1}: Impact level {HIGH | MEDIUM | LOW}

### Data Quality Issues Propagation
Known Issue: {ISSUE_DESCRIPTION}
└─ Propagates to:
   ├─ {DOWNSTREAM_TABLE}: High exposure
   ├─ {DOWNSTREAM_TABLE}: Medium exposure
   └─ {DOWNSTREAM_TABLE}: Low exposure

### Recommendations
1. {OPTIMIZATION_1}
2. {OPTIMIZATION_2}
3. {QUALITY_IMPROVEMENT}
```

---

## 7. PERFORMANCE TUNING RECOMMENDATIONS

```
TASK: Provide SQL Query Performance Optimization

CURRENT QUERY:
{SQL_QUERY}

EXECUTION STATS:
- Duration: {SECONDS} seconds
- Rows scanned: {SCANNED}
- Rows returned: {RETURNED}
- CPU time: {CPU_SECONDS}
- I/O time: {IO_SECONDS}
- Memory used: {MEMORY_MB}MB
- Estimated cost: {COST}

OPTIMIZATION ANALYSIS:

[QUERY PLAN ANALYSIS]
Table: {TABLE}
  - Estimated rows: {EST}
  - Actual rows: {ACTUAL}
  - Accuracy: {ACCURACY}%
  - Scan type: {FULL_SCAN | INDEX_RANGE | INDEX_SEEK}
  - Predicate: {PREDICATE}

[BOTTLENECK IDENTIFICATION]
Primary bottleneck: {BOTTLENECK_TYPE}
  - Component: {COMPONENT}
  - Time consumed: {TIME_PCT}%
  - Improvement potential: {IMPROVEMENT_PCT}%

[OPTIMIZATION RECOMMENDATIONS - RANKED BY IMPACT]

Option 1: {OPTIMIZATION_NAME}
- Expected improvement: {IMPROVEMENT_PCT}%
- Implementation: {SIMPLE | MODERATE | COMPLEX}
- SQL change:
  ```sql
  {NEW_SQL}
  ```
- Trade-offs: {TRADEOFFS}
- Testing requirements: {TESTING}

Option 2: {OPTIMIZATION_NAME}
- Expected improvement: {IMPROVEMENT_PCT}%
- Implementation: {COMPLEXITY}
- Index creation:
  ```sql
  CREATE INDEX {INDEX_NAME} ON {TABLE} ({COLUMNS});
  ```

Option 3: {OPTIMIZATION_NAME}
- Expected improvement: {IMPROVEMENT_PCT}%
- Implementation: {COMPLEXITY}
- Refactoring: {DESCRIPTION}

[COMBINED OPTIMIZATION]
Using all three options together:
- Expected total improvement: {TOTAL_PCT}%
- New estimated execution time: {TIME}s
- Estimated cost savings: ${SAVINGS}/month

[IMPLEMENTATION ROADMAP]
Phase 1 (Immediate): {OPTION_1} - Est. time: {TIME}
Phase 2 (Next sprint): {OPTION_2} - Est. time: {TIME}
Phase 3 (Future): {OPTION_3} - Est. time: {TIME}

[VALIDATION CHECKLIST]
- [ ] Query returns same results
- [ ] Performance improvement verified
- [ ] Regression testing passed
- [ ] Documentation updated
```

---

## Usage Instructions

1. **Select appropriate prompt** based on your task
2. **Fill in {PLACEHOLDERS}** with actual data
3. **Send to AI agent** (Claude, GPT-4, Copilot, etc.)
4. **Review output** for accuracy and completeness
5. **Iterate** if clarifications needed

## Example Invocation

```
Using Prompt #1 (ETL Optimization):

JOB_NAME: daily_sales_aggregation
DURATION: 4800 seconds (1h 20m)
SLA_SECONDS: 10800 (3h)
INPUT_COUNT: 9876543
OUTPUT_COUNT: 100000
MEMORY_MB: 6500
CPU_PERCENT: 78
COMPONENT_LIST: FileInput, Join, Aggregate, FileOutput
TIMING_DETAILS:
  - FileInput: 600s
  - Join: 1200s
  - Aggregate: 2400s (SLOWEST)
  - FileOutput: 600s

→ AI Agent provides:
  [BOTTLENECK] Aggregate component
  [ROOT CAUSE] Large GROUP BY with 7 dimensions
  [RECOMMENDATIONS]
    1. Use materialized aggregate table
    2. Add indexes on GROUP BY columns
    3. Pre-aggregate in separate step
```
