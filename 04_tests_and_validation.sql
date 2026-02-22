/*
================================================================================
  TEST & VALIDATION SCRIPT
  
  Run these queries in Snowflake to verify the holiday view, UDF, and 
  inline logic all produce correct results.
================================================================================
*/


-- ============================================================================
-- TEST 1: Verify the holiday view generates correct holidays for 2025-2026
-- ============================================================================
SELECT * FROM VW_US_FEDERAL_HOLIDAYS
WHERE YEAR IN (2025, 2026)
ORDER BY OBSERVED_DATE;

/*
  Expected 2025 holidays (observed dates):
    2025-01-01  New Year's Day (Wed)
    2025-01-20  MLK Jr. Day (Mon)
    2025-02-17  Presidents' Day (Mon)
    2025-05-26  Memorial Day (Mon)
    2025-06-19  Juneteenth (Thu)
    2025-07-04  Independence Day (Fri)
    2025-09-01  Labor Day (Mon)
    2025-10-13  Columbus Day (Mon)
    2025-11-11  Veterans Day (Tue)
    2025-11-27  Thanksgiving (Thu)
    2025-12-25  Christmas Day (Thu)

  Expected 2026 holidays (observed dates):
    2026-01-01  New Year's Day (Thu)
    2026-01-19  MLK Jr. Day (Mon)
    2026-02-16  Presidents' Day (Mon)
    2026-05-25  Memorial Day (Mon)
    2026-06-19  Juneteenth (Fri)
    2026-07-03  Independence Day (observed Fri, actual Jul 4 = Sat)
    2026-09-07  Labor Day (Mon)
    2026-10-12  Columbus Day (Mon)
    2026-11-11  Veterans Day (Wed)
    2026-11-26  Thanksgiving (Thu)
    2026-12-25  Christmas Day (Fri)
*/


-- ============================================================================
-- TEST 2: Basic UDF test — today's T-2
-- ============================================================================
SELECT 
    CURRENT_DATE                              AS today,
    DAYNAME(CURRENT_DATE)                     AS today_dow,
    GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 2) AS t_minus_2,
    GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 3) AS t_minus_3,
    GET_T2_BUSINESS_DAY()                       AS t2_shortcut;


-- ============================================================================
-- TEST 3: Edge cases — specific known dates
-- ============================================================================

-- Test: Monday 2026-01-05 → T-2 should be 2026-01-01 (Thu)? 
--       BUT Jan 1 is a holiday → T-2 = 2025-12-31 (Wed)
SELECT 
    '2026-01-05'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2026-01-05'::DATE, 2) AS t_minus_2;
-- Expected: 2025-12-31


-- Test: Monday 2026-07-06 → T-1 = Thu Jul 2 (skip Jul 3 observed holiday)
-- July 4 2026 = Saturday, so observed = Friday Jul 3
SELECT 
    '2026-07-06'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2026-07-06'::DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY('2026-07-06'::DATE, 2) AS t_minus_2;
-- Expected: T-1 = 2026-07-02, T-2 = 2026-07-01


-- Test: Monday after Thanksgiving 2026 (2026-11-30)
-- T-1 = Fri Nov 27, T-2 = Wed Nov 25 (skip Thu Nov 26 = Thanksgiving)
SELECT 
    '2026-11-30'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2026-11-30'::DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY('2026-11-30'::DATE, 2) AS t_minus_2;
-- Expected: T-1 = 2026-11-27, T-2 = 2026-11-25


-- Test: Tuesday after a 3-day weekend (MLK Day 2026 = Mon Jan 19)
-- 2026-01-20 (Tue) → T-1 = Fri Jan 16, T-2 = Thu Jan 15
SELECT
    '2026-01-20'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2026-01-20'::DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY('2026-01-20'::DATE, 2) AS t_minus_2;
-- Expected: T-1 = 2026-01-16, T-2 = 2026-01-15


-- Test: Year boundary — next year's NYD observed on Dec 31
-- 2027-01-01 (Fri) is a normal holiday, but 2028-01-01 (Sat) → observed 2027-12-31 (Fri)
-- On 2028-01-03 (Mon) → T-1 should skip Dec 31 (observed NYD) → T-1 = 2027-12-30 (Thu)
SELECT
    '2028-01-03'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2028-01-03'::DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY('2028-01-03'::DATE, 2) AS t_minus_2;
-- Expected: T-1 = 2027-12-30, T-2 = 2027-12-29


-- ============================================================================
-- TEST 4: T-2 for every day in January 2026 (visual inspection)
-- ⚠️  DEV-ONLY: Calls the UDF 62 times (31 days × 2 calls each).   -- FIXED: #13
--    Do NOT include in production pipelines — use for manual validation only.
-- ============================================================================
SELECT 
    cal_date,
    DAYNAME(cal_date) AS dow,
    GET_T_MINUS_N_BUSINESS_DAY(cal_date, 2) AS t_minus_2,
    DAYNAME(GET_T_MINUS_N_BUSINESS_DAY(cal_date, 2)) AS t2_dow
FROM (
    SELECT DATEADD('day', ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2026-01-01'::DATE) AS cal_date
    FROM TABLE(GENERATOR(ROWCOUNT => 31))
)
ORDER BY cal_date;


-- ============================================================================
-- TEST 5: Late-December year boundary (Christmas week)
-- 2026-12-25 (Fri) = Christmas. Dec 28=Mon, Dec 29=Tue, Dec 30=Wed.
-- T-1 from Dec 30 = Dec 29, T-2 = Dec 28
-- ============================================================================
SELECT 
    '2026-12-30'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2026-12-30'::DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY('2026-12-30'::DATE, 2) AS t_minus_2;
-- Expected: T-1 = 2026-12-29, T-2 = 2026-12-28


-- ============================================================================
-- TEST 6: January 2nd year boundary (crosses into previous year)
-- 2026-01-01 (Thu) = NYD holiday. Dec 31=Wed, Dec 30=Tue.
-- T-1 from Jan 2 = Dec 31, T-2 = Dec 30
-- ============================================================================
SELECT 
    '2026-01-02'::DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY('2026-01-02'::DATE, 1) AS t_minus_1,
    GET_T_MINUS_N_BUSINESS_DAY('2026-01-02'::DATE, 2) AS t_minus_2;
-- Expected: T-1 = 2025-12-31, T-2 = 2025-12-30


-- ============================================================================
-- TEST 7: N=0 input guard — should return NULL (no bday_rank = 0 exists)
-- ============================================================================
SELECT 
    CURRENT_DATE AS ref_date,
    GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 0) AS t_minus_0;
-- Expected: NULL (ROW_NUMBER() starts at 1, so rank 0 never matches)


-- ============================================================================
-- TEST 8: Holiday exclusion negative test
-- Verify that observed holidays NEVER appear as T-N output.
-- 2026-07-03 = observed Independence Day (Jul 4 is Saturday).
-- Check T-1 through T-5 around that week — none should return 2026-07-03.
-- ============================================================================
SELECT
    ref_date,
    n,
    GET_T_MINUS_N_BUSINESS_DAY(ref_date, n) AS result,
    CASE WHEN GET_T_MINUS_N_BUSINESS_DAY(ref_date, n) = '2026-07-03'::DATE
         THEN '❌ FAIL: returned observed holiday!'
         ELSE '✅ PASS'
    END AS check_status
FROM (
    SELECT cal_date AS ref_date, n.n
    FROM (
        SELECT DATEADD('day', ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2026-06-29'::DATE) AS cal_date
        FROM TABLE(GENERATOR(ROWCOUNT => 14))
    ) dates
    CROSS JOIN (SELECT 1 AS n UNION ALL SELECT 2 UNION ALL SELECT 3 UNION ALL SELECT 4 UNION ALL SELECT 5) n
)
ORDER BY ref_date, n;


-- ============================================================================
-- TEST 9: Macro-vs-UDF consistency test
-- Run this in a Coalesce node to verify both approaches return the same date.
-- Uncomment and paste into Coalesce:
-- ============================================================================
/*
SELECT
    {{ t_minus_business_days(2) }}       AS macro_result,
    GET_T2_BUSINESS_DAY()                AS udf_result,
    CASE WHEN {{ t_minus_business_days(2) }} = GET_T2_BUSINESS_DAY()
         THEN '✅ MATCH'
         ELSE '❌ MISMATCH'
    END AS consistency_check;
*/


-- ============================================================================
-- TEST 10: Practical usage — filter a table to T-2 data
-- ============================================================================

-- Example: Using the UDF
-- SELECT * FROM MY_SCHEMA.TRANSACTIONS
-- WHERE TRANSACTION_DATE = GET_T2_BUSINESS_DAY();

-- Example: Using the parameterized UDF
-- SELECT * FROM MY_SCHEMA.TRANSACTIONS
-- WHERE TRANSACTION_DATE = GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 2);
