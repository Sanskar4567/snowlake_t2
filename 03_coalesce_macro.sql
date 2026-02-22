{#
  FILE LOCATION: macros/t_minus_business_days.sql                    -- FIXED: #10
  Place this file in your Coalesce project's /macros directory so it
  is available across all nodes in the project.
  DEPLOYMENT ORDER: Deploy File 1 (view) → File 2 (UDF) → File 3 (macro, no deploy needed)
#}
{#
================================================================================
  COALESCE MACRO: t_minus_business_days(n)
  
  Returns a scalar subquery that computes the date N business days before
  CURRENT_DATE, excluding US weekends and US Federal Public Holidays.
  
  Usage in any Coalesce node:
  
    WHERE transaction_date = {{ t_minus_business_days(2) }}
    WHERE report_date >= {{ t_minus_business_days(5) }}
  
  Option A: Calls the UDF (requires 01 + 02 to be deployed first)
  Option B: Fully inline SQL (zero dependencies — self-contained)
  
  Default: Option B (inline) for maximum portability.
================================================================================
#}


{#-- ========== OPTION A: UDF-based (simple, requires UDF deployed) ========== --#}

{% macro t_minus_business_days_udf(n=2) %}
GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, {{ n }})
{% endmacro %}


{#-- ========== OPTION B: Fully inline SQL (no dependencies) ========== --#}

{% macro t_minus_business_days(n=2) %}
{% if n < 1 %}
    {{ exceptions.raise_compiler_error("t_minus_business_days(n) requires n >= 1, got n=" ~ n) }}
{% endif %}
(
    WITH _yr AS (
        SELECT YEAR(CURRENT_DATE) AS y
    ),
    _us_holidays AS (
        SELECT 
            CASE 
                WHEN DAYOFWEEKISO(raw_date) = 6 THEN DATEADD('day', -1, raw_date)
                WHEN DAYOFWEEKISO(raw_date) = 7 THEN DATEADD('day',  1, raw_date)
                ELSE raw_date
            END AS observed_date
        FROM _yr,
        LATERAL (
            -- Fixed-date holidays
            SELECT DATE_FROM_PARTS(y, 1, 1)   AS raw_date  -- New Year's Day
            UNION ALL SELECT DATE_FROM_PARTS(y, 6, 19)      -- Juneteenth
            UNION ALL SELECT DATE_FROM_PARTS(y, 7, 4)       -- Independence Day
            UNION ALL SELECT DATE_FROM_PARTS(y, 11, 11)     -- Veterans Day
            UNION ALL SELECT DATE_FROM_PARTS(y, 12, 25)     -- Christmas Day
            -- Floating holidays
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y,1,1)), 'Monday'))   -- MLK Day (3rd Mon Jan)
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y,2,1)), 'Monday'))   -- Presidents' Day (3rd Mon Feb)
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y,5,25)), 'Monday')                      -- Memorial Day (last Mon May)
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y,9,1)), 'Monday')                       -- Labor Day (1st Mon Sep)
            UNION ALL SELECT DATEADD('week', 1, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y,10,1)), 'Monday'))  -- Columbus Day (2nd Mon Oct)
            UNION ALL SELECT DATEADD('week', 3, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y,11,1)), 'Thursday'))-- Thanksgiving (4th Thu Nov)
            -- ===== PREVIOUS YEAR holidays (full set, for year-boundary safety) =====
            UNION ALL SELECT DATE_FROM_PARTS(y-1, 1, 1)                                                              -- Prev NYD
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y-1,1,1)), 'Monday'))     -- Prev MLK
            UNION ALL SELECT DATEADD('week', 2, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y-1,2,1)), 'Monday'))     -- Prev Presidents'
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y-1,5,25)), 'Monday')                         -- Prev Memorial
            UNION ALL SELECT DATE_FROM_PARTS(y-1, 6, 19)                                                              -- Prev Juneteenth
            UNION ALL SELECT DATE_FROM_PARTS(y-1, 7, 4)                                                               -- Prev Independence
            UNION ALL SELECT NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y-1,9,1)), 'Monday')                          -- Prev Labor
            UNION ALL SELECT DATEADD('week', 1, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y-1,10,1)), 'Monday'))     -- Prev Columbus
            UNION ALL SELECT DATE_FROM_PARTS(y-1, 11, 11)                                                             -- Prev Veterans
            UNION ALL SELECT DATEADD('week', 3, NEXT_DAY(DATEADD('day',-1, DATE_FROM_PARTS(y-1,11,1)), 'Thursday'))   -- Prev Thanksgiving
            UNION ALL SELECT DATE_FROM_PARTS(y-1, 12, 25)                                                             -- Prev Christmas
            -- Next year's New Year (if Jan 1 falls on Sat, observed = Dec 31 current year)
            UNION ALL SELECT DATE_FROM_PARTS(y+1, 1, 1)
        ) _h
    ),
    _date_spine AS (
        SELECT DATEADD('day', -(ROW_NUMBER() OVER (ORDER BY SEQ4())), CURRENT_DATE) AS cal_date
        FROM TABLE(GENERATOR(ROWCOUNT => {{ (n * 4 + 15) | int }}))
    ),
    _business_days AS (
        SELECT 
            cal_date,
            ROW_NUMBER() OVER (ORDER BY cal_date DESC) AS bday_rank
        FROM _date_spine
        WHERE DAYOFWEEKISO(cal_date) NOT IN (6, 7)
          AND cal_date NOT IN (SELECT observed_date FROM _us_holidays)
    )
    SELECT cal_date 
    FROM _business_days 
    WHERE bday_rank = {{ n }}
)
{% endmacro %}


{#-- ========== USAGE EXAMPLES ========== --#}
{#
  
  -- Filter to T-2 business day:
  SELECT * FROM my_table
  WHERE report_date = {{ t_minus_business_days(2) }}

  -- Filter to T-1 business day:
  SELECT * FROM my_table
  WHERE report_date = {{ t_minus_business_days(1) }}

  -- Use in a SELECT for debugging:
  SELECT {{ t_minus_business_days(2) }} AS t_minus_2_date

  -- UDF version (if UDF is deployed):
  SELECT * FROM my_table
  WHERE report_date = {{ t_minus_business_days_udf(2) }}

#}
