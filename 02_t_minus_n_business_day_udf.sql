/*
================================================================================
  UDF: GET_T_MINUS_N_BUSINESS_DAY
  
  Returns the date that is exactly N business days BEFORE the given reference 
  date, excluding weekends (Sat/Sun) and US Federal Public Holidays (observed).
  
  Parameters:
    - REF_DATE  (DATE)    : The starting date (typically CURRENT_DATE)
    - N         (INTEGER) : Number of business days to go back (e.g., 2 for T-2)
  
  Returns: DATE
  
  Depends on: VW_US_FEDERAL_HOLIDAYS (the view from 01_us_federal_holidays_view.sql)
  
  Approach: Pure SQL using GENERATOR + window function. 
  Generates the last 60 calendar days (enough to cover up to ~T-20), 
  filters to business days only, ranks them, and returns rank = N.
================================================================================
*/

-- NOTE: Replace ${SCHEMA} with your target schema (e.g., ANALYTICS.PUBLIC)
CREATE OR REPLACE FUNCTION ${SCHEMA}.GET_T_MINUS_N_BUSINESS_DAY(REF_DATE DATE, N INTEGER)
RETURNS DATE
LANGUAGE SQL
AS
$$
    -- Guard: N must be >= 1; returns NULL for invalid input
    SELECT IFF(N < 1, NULL, (
        SELECT cal_date
        FROM (
            SELECT 
                cal_date,
                ROW_NUMBER() OVER (ORDER BY cal_date DESC) AS bday_rank
            FROM (
                -- Generate last 60 calendar days before REF_DATE (covers up to ~T-20)
                SELECT DATEADD('day', -(ROW_NUMBER() OVER (ORDER BY SEQ4())), REF_DATE) AS cal_date
                FROM TABLE(GENERATOR(ROWCOUNT => 60))
            ) spine
            WHERE DAYOFWEEKISO(cal_date) NOT IN (6, 7)   -- Exclude Sat (6) and Sun (7)
              AND cal_date NOT IN (
                  SELECT OBSERVED_DATE 
                  FROM ${SCHEMA}.VW_US_FEDERAL_HOLIDAYS
              )
        ) ranked
        WHERE bday_rank = N
    ))
$$;


/*
================================================================================
  CONVENIENCE WRAPPER: GET_T2_BUSINESS_DAY
  
  Returns T-2 business day from CURRENT_DATE.   
  Just a shortcut so users can call  SELECT GET_T2_BUSINESS_DAY()  directly.
================================================================================
*/

-- NOTE: Replace ${SCHEMA} with your target schema (e.g., ANALYTICS.PUBLIC)
CREATE OR REPLACE FUNCTION ${SCHEMA}.GET_T2_BUSINESS_DAY()
RETURNS DATE
LANGUAGE SQL
AS
$$
    SELECT ${SCHEMA}.GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 2)
$$;


/*
================================================================================
  GRANT STATEMENTS
  
  Replace ${ROLE} with the role(s) that need access (e.g., COALESCE_ROLE, 
  ANALYST_ROLE, PUBLIC, etc.).
================================================================================
*/

GRANT SELECT ON VIEW ${SCHEMA}.VW_US_FEDERAL_HOLIDAYS TO ROLE ${ROLE};
GRANT USAGE ON FUNCTION ${SCHEMA}.GET_T_MINUS_N_BUSINESS_DAY(DATE, INTEGER) TO ROLE ${ROLE};
GRANT USAGE ON FUNCTION ${SCHEMA}.GET_T2_BUSINESS_DAY() TO ROLE ${ROLE};


/*
================================================================================
  ALTERNATIVE: Pure Inline SQL (no UDF required)
  
  Copy-paste this CTE into any query where you need the T-2 business day date.
  This is completely self-contained — no view or UDF dependencies.
  
  ⚠️  WARNING: PARITY WITH UDF VERSION
  This inline SQL generates holidays for cur_yr - 1, cur_yr, and cur_yr + 1
  (3 years). The UDF uses VW_US_FEDERAL_HOLIDAYS which covers ±2 years (5 years).
  For T-2 through T-10, the 3-year inline version is equivalent.
  For very large N (T-15+) near year boundaries, prefer the UDF version as
  the inline version may miss holidays from 2 years ago.
  When in doubt, use the UDF — it is the authoritative source of truth.
================================================================================
*/

-- Uncomment below to use inline:

/*
WITH year_params AS (
    SELECT YEAR(CURRENT_DATE) AS cur_yr
),
us_holidays AS (
    SELECT DISTINCT observed_date
    FROM (
        SELECT 
            raw_date,
            CASE 
                WHEN DAYOFWEEKISO(raw_date) = 6 THEN DATEADD('day', -1, raw_date)
                WHEN DAYOFWEEKISO(raw_date) = 7 THEN DATEADD('day',  1, raw_date)
                ELSE raw_date
            END AS observed_date
        FROM year_params,
        LATERAL (
            -- ===== CURRENT YEAR holidays =====
            SELECT DATE_FROM_PARTS(cur_yr, 1, 1) AS raw_date                                                        -- New Year's Day
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr,1,1)),'Monday'))   -- MLK Day
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr,2,1)),'Monday'))   -- Presidents' Day
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr,5,25)),'Monday')                      -- Memorial Day
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr, 6, 19)                                                          -- Juneteenth
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr, 7, 4)                                                           -- Independence Day
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr,9,1)),'Monday')                       -- Labor Day
            UNION ALL SELECT DATEADD('week', 1, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr,10,1)),'Monday'))  -- Columbus Day
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr, 11, 11)                                                         -- Veterans Day
            UNION ALL SELECT DATEADD('week', 3, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr,11,1)),'Thursday'))-- Thanksgiving
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr, 12, 25)                                                         -- Christmas Day
            -- ===== PREVIOUS YEAR holidays (full set, for year-boundary safety) =====
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr-1, 1, 1)
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr-1,1,1)),'Monday'))
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr-1,2,1)),'Monday'))
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr-1,5,25)),'Monday')
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr-1, 6, 19)
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr-1, 7, 4)
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr-1,9,1)),'Monday')
            UNION ALL SELECT DATEADD('week', 1, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr-1,10,1)),'Monday'))
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr-1, 11, 11)
            UNION ALL SELECT DATEADD('week', 3, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(cur_yr-1,11,1)),'Thursday'))
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr-1, 12, 25)
            -- ===== NEXT YEAR New Year's Day (observed Dec 31 if Jan 1 = Sat) =====
            UNION ALL SELECT DATE_FROM_PARTS(cur_yr+1, 1, 1)
        ) h
    )
),
date_spine AS (
    SELECT DATEADD('day', -(ROW_NUMBER() OVER (ORDER BY SEQ4())), CURRENT_DATE) AS cal_date
    FROM TABLE(GENERATOR(ROWCOUNT => 60))
),
business_days AS (
    SELECT 
        cal_date,
        ROW_NUMBER() OVER (ORDER BY cal_date DESC) AS bday_rank
    FROM date_spine
    WHERE DAYOFWEEKISO(cal_date) NOT IN (6, 7)
      AND cal_date NOT IN (SELECT observed_date FROM us_holidays)
)
SELECT cal_date AS t_minus_2_date
FROM business_days
WHERE bday_rank = 2;
*/
