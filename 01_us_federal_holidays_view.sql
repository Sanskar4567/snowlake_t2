/*
================================================================================
  VIEW: VW_US_FEDERAL_HOLIDAYS
  
  Dynamically generates all 11 US Federal Public Holidays (with observed-date 
  shifting) for CURRENT_YEAR - 5  through  CURRENT_YEAR + 5.  -- FIXED: #11
  
  No maintenance required — works for any year automatically.
  
  Holiday list (OPM / US Federal):
    1. New Year's Day            – January 1
    2. MLK Jr. Day               – 3rd Monday of January
    3. Presidents' Day           – 3rd Monday of February
    4. Memorial Day              – Last Monday of May
    5. Juneteenth                – June 19
    6. Independence Day          – July 4
    7. Labor Day                 – 1st Monday of September
    8. Columbus Day              – 2nd Monday of October
    9. Veterans Day              – November 11
   10. Thanksgiving Day          – 4th Thursday of November
   11. Christmas Day             – December 25

  Observed-date rule (federal):
    - If holiday falls on Saturday → observed on preceding Friday
    - If holiday falls on Sunday  → observed on following Monday
================================================================================
*/

-- NOTE: Replace ${SCHEMA} with your target schema (e.g., ANALYTICS.PUBLIC)
CREATE OR REPLACE VIEW ${SCHEMA}.VW_US_FEDERAL_HOLIDAYS AS

WITH year_spine AS (
    -- Generate a range of years: current year ± 5  -- FIXED: #11 (expanded from ±2)
    SELECT YEAR(CURRENT_DATE) - 5 + ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1 AS yr
    FROM TABLE(GENERATOR(ROWCOUNT => 11))  -- FIXED: #11 (was 5, now 11 for ±5 range)
),

-- Helper: compute the Nth occurrence of a given weekday in a month
-- DOW convention: 1=Monday ... 7=Sunday (ISO)
raw_holidays AS (
    SELECT yr, holiday_name, raw_date,
           -- Apply observed-date rule
           CASE 
               WHEN DAYOFWEEKISO(raw_date) = 6  -- Saturday → Friday
                    THEN DATEADD('day', -1, raw_date)
               WHEN DAYOFWEEKISO(raw_date) = 7  -- Sunday → Monday
                    THEN DATEADD('day',  1, raw_date)
               ELSE raw_date
           END AS observed_date
    FROM year_spine,
    LATERAL (
        SELECT 'New Year''s Day' AS holiday_name,
               DATE_FROM_PARTS(yr, 1, 1) AS raw_date
        UNION ALL
        -- MLK Jr. Day: 3rd Monday of January
        -- First day of month, find first Monday, then add 2 weeks
        SELECT 'Martin Luther King Jr. Day',
               DATEADD('week', 2, 
                   NEXT_DAY(DATEADD('day', -1, DATE_FROM_PARTS(yr, 1, 1)), 'Monday')
               )
        UNION ALL
        -- Presidents' Day: 3rd Monday of February
        SELECT 'Presidents'' Day',
               DATEADD('week', 2,
                   NEXT_DAY(DATEADD('day', -1, DATE_FROM_PARTS(yr, 2, 1)), 'Monday')
               )
        UNION ALL
        -- Memorial Day: Last Monday of May
        -- = First Monday on or after May 25
        SELECT 'Memorial Day',
               NEXT_DAY(DATEADD('day', -1, DATE_FROM_PARTS(yr, 5, 25)), 'Monday')
        UNION ALL
        -- Juneteenth: June 19
        SELECT 'Juneteenth National Independence Day',
               DATE_FROM_PARTS(yr, 6, 19)
        UNION ALL
        -- Independence Day: July 4
        SELECT 'Independence Day',
               DATE_FROM_PARTS(yr, 7, 4)
        UNION ALL
        -- Labor Day: 1st Monday of September
        SELECT 'Labor Day',
               NEXT_DAY(DATEADD('day', -1, DATE_FROM_PARTS(yr, 9, 1)), 'Monday')
        UNION ALL
        -- Columbus Day: 2nd Monday of October
        SELECT 'Columbus Day',
               DATEADD('week', 1,
                   NEXT_DAY(DATEADD('day', -1, DATE_FROM_PARTS(yr, 10, 1)), 'Monday')
               )
        UNION ALL
        -- Veterans Day: November 11
        SELECT 'Veterans Day',
               DATE_FROM_PARTS(yr, 11, 11)
        UNION ALL
        -- Thanksgiving: 4th Thursday of November
        SELECT 'Thanksgiving Day',
               DATEADD('week', 3,
                   NEXT_DAY(DATEADD('day', -1, DATE_FROM_PARTS(yr, 11, 1)), 'Thursday')
               )
        UNION ALL
        -- Christmas Day: December 25
        SELECT 'Christmas Day',
               DATE_FROM_PARTS(yr, 12, 25)
    ) holidays
)

SELECT DISTINCT
    yr                          AS YEAR,
    holiday_name                AS HOLIDAY_NAME,
    raw_date                    AS ACTUAL_DATE,
    observed_date               AS OBSERVED_DATE
FROM raw_holidays
ORDER BY observed_date;
