/*
================================================================================
  00_README.sql — MASTER DEPLOYMENT GUIDE                         -- FIXED: #12
  
  Snowflake T-N Business Day Solution
  Dynamically calculates T-N business days from any date, excluding 
  US weekends (Sat/Sun) and all 11 US Federal Public Holidays.
================================================================================


  DEPLOYMENT ORDER (dependencies flow top → down):
  ─────────────────────────────────────────────────
  
  Step 1)  01_us_federal_holidays_view.sql
           Creates: ${SCHEMA}.VW_US_FEDERAL_HOLIDAYS
           Type:    VIEW (no storage, computed on read)
           Depends: Nothing
  
  Step 2)  02_t_minus_n_business_day_udf.sql
           Creates: ${SCHEMA}.GET_T_MINUS_N_BUSINESS_DAY(DATE, INTEGER)
                    ${SCHEMA}.GET_T2_BUSINESS_DAY()
           Type:    SQL UDFs
           Depends: VW_US_FEDERAL_HOLIDAYS (from Step 1)
           Also:    GRANT statements for roles at end of file
  
  Step 3)  03_coalesce_macro.sql
           Place:   macros/t_minus_business_days.sql in your Coalesce project
           Type:    Jinja2 macro (no Snowflake deploy needed)
           Depends: Option A (UDF-based) needs Steps 1+2 deployed
                    Option B (inline) is self-contained — no dependencies
  
  Step 4)  04_tests_and_validation.sql
           Run manually after Steps 1+2 to validate correctness.
           NOT a production artifact — dev/QA only.


  REQUIRED SNOWFLAKE PRIVILEGES:
  ──────────────────────────────
  
  To DEPLOY (run the DDL):
    - CREATE VIEW     on ${SCHEMA}
    - CREATE FUNCTION on ${SCHEMA}
    - GRANT           privilege (to grant access to other roles)
  
  To USE (query the objects):
    - USAGE on the database and schema containing the objects
    - SELECT on VW_US_FEDERAL_HOLIDAYS  (granted in Step 2)
    - USAGE on GET_T_MINUS_N_BUSINESS_DAY / GET_T2_BUSINESS_DAY (granted in Step 2)


  SCHEMA PLACEHOLDER:
  ───────────────────
  
  All DDL uses ${SCHEMA} as a placeholder. Before running, replace it with 
  your actual schema, e.g.:
  
    Find:    ${SCHEMA}
    Replace: MY_DATABASE.MY_SCHEMA
  
  Or set a session variable:
  
    SET SCHEMA = 'MY_DATABASE.MY_SCHEMA';


  ROLE PLACEHOLDER:
  ─────────────────
  
  GRANT statements in File 2 use ${ROLE}. Replace with the role(s) that 
  need access, e.g.:
  
    Find:    ${ROLE}
    Replace: COALESCE_ROLE
  
  Run GRANTs multiple times for multiple roles.


  USAGE EXAMPLES:
  ───────────────
  
  -- 1. Direct SQL: Get T-2 business day from today
  SELECT GET_T2_BUSINESS_DAY();
  
  -- 2. Direct SQL: Get T-N business day from any date
  SELECT GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 5);  -- T-5
  SELECT GET_T_MINUS_N_BUSINESS_DAY('2026-07-06'::DATE, 2);  -- T-2 from specific date
  
  -- 3. Filter a table to T-2 data
  SELECT * FROM MY_SCHEMA.TRANSACTIONS
  WHERE TRANSACTION_DATE = GET_T2_BUSINESS_DAY();
  
  -- 4. Coalesce macro (in any node):
  --    WHERE report_date = {{ t_minus_business_days(2) }}
  --    WHERE report_date = {{ t_minus_business_days_udf(2) }}
  
  -- 5. Check the holiday calendar
  SELECT * FROM VW_US_FEDERAL_HOLIDAYS
  WHERE YEAR = YEAR(CURRENT_DATE)
  ORDER BY OBSERVED_DATE;


  OBJECT DEPENDENCY GRAPH:
  ────────────────────────
  
  VW_US_FEDERAL_HOLIDAYS  (view, standalone)
       │
       └──► GET_T_MINUS_N_BUSINESS_DAY(DATE, INT)  (UDF, reads the view)
                │
                └──► GET_T2_BUSINESS_DAY()  (wrapper UDF, calls parent)
  
  Coalesce Macro (Option A) ──► calls GET_T_MINUS_N_BUSINESS_DAY
  Coalesce Macro (Option B) ──► self-contained inline SQL (no dependencies)


  COVERED HOLIDAYS (11 US Federal):
  ──────────────────────────────────
  
   #  Holiday                    Rule
   1  New Year's Day             January 1
   2  MLK Jr. Day                3rd Monday of January
   3  Presidents' Day            3rd Monday of February
   4  Memorial Day               Last Monday of May
   5  Juneteenth                 June 19
   6  Independence Day           July 4
   7  Labor Day                  1st Monday of September
   8  Columbus Day               2nd Monday of October
   9  Veterans Day               November 11
  10  Thanksgiving               4th Thursday of November
  11  Christmas Day              December 25
  
  Observed-date rule: Sat → preceding Fri, Sun → following Mon.
  View covers CURRENT_YEAR ± 5 (11 years total).


  ADDING CUSTOM HOLIDAYS:
  ───────────────────────
  
  To add company-specific holidays (e.g., day after Thanksgiving), add 
  UNION ALL rows to the LATERAL subquery in File 1 (view) and File 3 
  (macro Option B inline list).

*/
