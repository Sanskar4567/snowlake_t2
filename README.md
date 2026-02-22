# Snowflake T-2 Business Day Solution

## Overview
Automatically returns data for **T-2 business days** relative to `CURRENT_DATE`, excluding US weekends and US Federal Public Holidays. Fully dynamic — no hardcoded dates.

## What This Solution Does

When you run a query, it **automatically calculates the date that is N business days ago** (default: T-2) from today. It skips:
- **Saturdays and Sundays**
- **All 11 US Federal Public Holidays** (with observed-date shifting: Saturday → Friday, Sunday → Monday)

Everything is **dynamic** — no hardcoded dates, works correctly whenever the query runs.

**Example:** If today is Monday July 6, 2026, and you ask for T-2:

| Step | Date | Reason |
|------|------|---------|
| Go back 1 day | Sun Jul 5 | Skip — weekend |
| Go back 2 days | Sat Jul 4 | Skip — weekend |
| Go back 3 days | Fri Jul 3 | Skip — observed Independence Day |
| Go back 4 days | Thu Jul 2 | ✅ Business day #1 |
| Go back 5 days | Wed Jul 1 | ✅ **Business day #2 = T-2 result** |

## Files

| File | Purpose |
|------|---------|
| `00_README.sql` | Master deployment guide with dependency graph, required privileges, schema/role placeholders, usage examples |
| `01_us_federal_holidays_view.sql` | View that dynamically generates all 11 US Federal Holidays with observed-date shifting, for current year ± 5 |
| `02_t_minus_n_business_day_udf.sql` | Snowflake SQL UDF `GET_T_MINUS_N_BUSINESS_DAY(date, n)` + convenience wrapper `GET_T2_BUSINESS_DAY()` + standalone inline SQL alternative |
| `03_coalesce_macro.sql` | Coalesce Jinja macro `t_minus_business_days(n)` — both UDF-based and fully inline (zero-dependency) versions |
| `04_tests_and_validation.sql` | Test queries covering edge cases: year boundaries, holiday weeks, 3-day weekends, Thanksgiving week, etc. |

## Step-by-Step Implementation

### Step 1 — Replace placeholders in the SQL files

Before running anything, open Files 01 and 02 and do a find-and-replace:

| Placeholder | Replace with | Example |
|---|---|---|
| `${SCHEMA}` | Your fully-qualified schema | `MY_DATABASE.MY_SCHEMA` |
| `${ROLE}` | The role that needs access | `COALESCE_ROLE` |

> If you need to grant access to multiple roles, duplicate the GRANT lines in File 02 for each role.

---

### Step 2 — Run File 01 in Snowflake (Holiday View)

Open `01_us_federal_holidays_view.sql` and run the entire file in Snowflake.

This creates: `MY_DATABASE.MY_SCHEMA.VW_US_FEDERAL_HOLIDAYS`

Verify it worked:
```sql
SELECT * FROM MY_DATABASE.MY_SCHEMA.VW_US_FEDERAL_HOLIDAYS
WHERE YEAR = 2026
ORDER BY OBSERVED_DATE;
-- Should return 11 rows (one per US federal holiday for 2026)
```

---

### Step 3 — Run File 02 in Snowflake (UDFs + Grants)

Open `02_t_minus_n_business_day_udf.sql` and run the entire file in Snowflake.

This creates:
- `MY_DATABASE.MY_SCHEMA.GET_T_MINUS_N_BUSINESS_DAY(DATE, INTEGER)`
- `MY_DATABASE.MY_SCHEMA.GET_T2_BUSINESS_DAY()`
- Runs `GRANT` statements so your roles can use them

Verify it worked:
```sql
SELECT GET_T2_BUSINESS_DAY();
-- Should return a date 2 business days before today

SELECT GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 5);
-- Should return a date 5 business days before today
```

---

### Step 4 — Add the macro to Coalesce

Copy the full contents of `03_coalesce_macro.sql` into your Coalesce project at:

```
macros/t_minus_business_days.sql
```

> No Snowflake deployment needed for this file — it is a Jinja2 macro used only by Coalesce at compile time.

Two options are included in the macro file:
- **Option A** (`t_minus_business_days_udf`) — calls the Snowflake UDF. Requires Steps 2 and 3 to be done first.
- **Option B** (`t_minus_business_days`) — fully inline SQL, zero dependencies. Works even without the UDF deployed.

---

### Step 5 — Run validation tests

Open `04_tests_and_validation.sql` and run each test block individually in Snowflake to verify correctness.

> ⚠️ These are dev/QA tests only. Do not include them in production pipeline runs.

Key tests to check:
- **Test 1** — holiday view returns correct 2025/2026 dates
- **Test 3** — edge cases: Jan boundary, Thanksgiving week, MLK Day, observed holidays
- **Test 7** — `N=0` returns NULL (input guard working)
- **Test 8** — no observed holiday date ever appears as a T-N output

---

### Step 6 — Use it in your queries

**In raw Snowflake SQL:**
```sql
-- Shortcut: T-2 from today
SELECT GET_T2_BUSINESS_DAY();

-- Parameterized: T-N from today
SELECT GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, 2);

-- Filter a table to T-2 data
SELECT * FROM MY_SCHEMA.TRANSACTIONS
WHERE TRANSACTION_DATE = GET_T2_BUSINESS_DAY();
```

**In Coalesce nodes — Option A (calls UDF):**
```sql
WHERE report_date = {{ t_minus_business_days_udf(2) }}
```

**In Coalesce nodes — Option B (fully inline, no dependencies):**
```sql
WHERE report_date = {{ t_minus_business_days(2) }}
```

**Using multiple T-N values in the same Coalesce node:**
```sql
WHERE start_date >= {{ t_minus_business_days(5) }}
  AND end_date   <= {{ t_minus_business_days(2) }}
```

---

### Object Dependency Graph

```
VW_US_FEDERAL_HOLIDAYS  (view, standalone)
     │
     └──► GET_T_MINUS_N_BUSINESS_DAY(DATE, INT)  (UDF, reads the view)
               │
               └──► GET_T2_BUSINESS_DAY()  (wrapper UDF, calls parent)

Coalesce Macro Option A ──► calls GET_T_MINUS_N_BUSINESS_DAY
Coalesce Macro Option B ──► self-contained inline SQL (no dependencies)
```

## Holidays Covered (11 US Federal)

| # | Holiday | Rule |
|---|---------|------|
| 1 | New Year's Day | January 1 |
| 2 | MLK Jr. Day | 3rd Monday of January |
| 3 | Presidents' Day | 3rd Monday of February |
| 4 | Memorial Day | Last Monday of May |
| 5 | Juneteenth | June 19 |
| 6 | Independence Day | July 4 |
| 7 | Labor Day | 1st Monday of September |
| 8 | Columbus Day | 2nd Monday of October |
| 9 | Veterans Day | November 11 |
| 10 | Thanksgiving | 4th Thursday of November |
| 11 | Christmas Day | December 25 |

**Observed-date rule:** Saturday holidays → observed Friday; Sunday holidays → observed Monday.

## Against Your Requirements

| Requirement | How it's met |
|---|---|
| Exclude Saturdays and Sundays | `DAYOFWEEKISO(cal_date) NOT IN (6, 7)` |
| Exclude US Federal Public Holidays | `VW_US_FEDERAL_HOLIDAYS` view with observed-date shifting |
| T-2 from `CURRENT_DATE` | `GET_T2_BUSINESS_DAY()` / `t_minus_business_days(2)` |
| Dynamic — no hardcoded dates | All date math is relative to `CURRENT_DATE` / `YEAR(CURRENT_DATE)` |
| Reusable in Snowflake | UDFs callable from any query or pipeline |
| Reusable in Coalesce as macro | `macros/t_minus_business_days.sql` usable across all nodes |
| Works for T-N (not just T-2) | `GET_T_MINUS_N_BUSINESS_DAY(CURRENT_DATE, N)` accepts any N ≥ 1 |

## Architecture Choices

- **View over physical table** for holidays: zero maintenance, works for any year automatically
- **SQL UDF** (not JavaScript): no privilege issues, better performance, simpler debugging
- **60-day lookback window**: safely covers up to T-20 even in worst case (consecutive holidays + weekends)
- **Dynamic ROWCOUNT in macro**: `n * 4 + 15` scales automatically with N
- **Inline macro option**: for environments where UDF deployment isn't possible
- **Year range ±5**: covers historical reporting without ever needing manual updates

## Bugs Fixed (Audit Trail)

| # | Bug | Fix |
|---|---|---|
| 2 | Year boundary — missing next year's New Year's Day observed date | Added `DATE_FROM_PARTS(y+1, 1, 1)` to inline holiday lists |
| 3 | `ROWCOUNT` too low for large N | UDF: `30 → 60`; macro: dynamic `n*4+15` |
| 4 | No schema prefix on DDL objects | Added `${SCHEMA}.` to all `CREATE` statements |
| 5 | Missing test cases | 5 new edge-case tests added (year boundaries, N=0, holiday exclusion, macro-vs-UDF) |
| 6 | No input validation for N < 1 | `IFF(N < 1, NULL, ...)` in UDF; Jinja guard in macro |
| 7 | No GRANT statements | `GRANT SELECT / USAGE` added in File 02 |
| 8 | No `DISTINCT` on view output | `SELECT DISTINCT` added to final view query |
| 9 | Inline / UDF holiday coverage divergence | Full previous-year holiday set added to both inline versions |
| 10 | No macro file placement docs | `FILE LOCATION` header added to File 03 |
| 11 | View year range ±2 too narrow | Expanded to ±5 (`ROWCOUNT => 11`) |
| 12 | No deployment README | `00_README.sql` master guide created |
| 13 | Test 4 had no performance warning | `DEV-ONLY` warning comment added |
