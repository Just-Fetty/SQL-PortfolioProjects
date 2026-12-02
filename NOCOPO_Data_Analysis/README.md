# Nigerian Public Procurement Analysis (NOCOPO Data) | SQL Server

An analysis of Nigerian federal public procurement awards using open contracting data from the Nigeria Open Contracting Portal (NOCOPO). The project answers 15 business questions, from intermediate to advanced, on award values, agencies (MDAs), vendors, timing and payments, and documents every data-quality problem found along the way.

**Tools:** SQL Server Express, SQL Server Management Studio (SSMS)
**Analysis window:** 1 January 2018 to 31 December 2026 (award date)
**Script:** `NOCOPO_Analysis.sql` (every query below, in order, with a heading comment per question)

> **A note on interpretation.** This project measures patterns in published data. A large value, a missing field or a vendor appearing in many agencies is not evidence of wrongdoing. Where a result looks unusual, it is flagged as unverified and not explained away.

---

## 1. Dataset

NOCOPO open contracting export, imported as 12 tables:

| Table                                            | Rows    |
| ------------------------------------------------ | ------- |
| main                                             | 98,866  |
| parties                                          | 114,477 |
| planning_milestones                              | 216,452 |
| tender_items                                     | 47,022  |
| tender_milestones                                | 38,569  |
| awards                                           | 17,431  |
| awards_suppliers                                 | 17,431  |
| contracts                                        | 17,055  |
| contracts_items                                  | 43,396  |
| contracts_milestones                             | 14,906  |
| contracts_implementation_milestones              | 27,984  |
| contracts_implementation_transactions (payments) | 13,629  |

**Key links:** every table joins on `main_ocid` (to `main.ocid`). Vendor names come from `awards_suppliers.name` (joined on `main_ocid` and `awards_id = awards.id`). Agency (MDA) names come from `main.buyer_name`. Payments (`contracts_implementation_transactions`) link to contracts through `contracts_id`.

---

## 2. How the data was prepared

1. **Import.** All columns were imported as `nvarchar(max)` with nulls allowed, because the import wizard failed on numeric and date columns (for example, a value of 169,000,000 overflowed the guessed decimal type). Types are converted inside SQL instead.
2. **Cleaned copy.** The raw `awards` table is left untouched. A working copy, `awards_clean`, is created with `SELECT * INTO`, and `value_amount` is converted to `DECIMAL(20,2)`. All award queries run on `awards_clean`.
3. **Row-count check.** A `UNION ALL` query confirms that all 12 tables loaded completely.
4. **Dates stay as text.** Dates are ISO text (for example `2021-05-14T00:00:00Z`), so the year is `LEFT([date], 4)` and the month is `LEFT([date], 7)`. Using `LEFT` keeps the year attached to the month and sorts in date order.
5. **Join checks.** The join `awards_clean.main_ocid = main.ocid` returns exactly one row per award (15,260 rows for the analysis window, equal to the sum of the yearly award counts), so no award is counted twice.
6. **A typed view** (`v_awards`) is created in the script (`CREATE VIEW` must be the only statement in its batch, so it is followed by `GO`). It converts dates and amounts with `TRY_CAST` and keeps only the latest release per tender from `main` (`ROW_NUMBER`), so it is used for the conversion check (dates and amounts that failed to convert). The 15 question queries themselves run on `awards_clean`.

---

## 3. Data-quality findings

### 3.1 Missing award dates (2,630 awards)

- 2,630 of the 17,431 awards (about 15%) have **no date in the source file**. The number of blank dates equals the number of failed conversions, so the cleaning step is not the cause.
- By status: **active 2,589**, pending 26, cancelled 11, unsuccessful 4. The blanks are real awards, not mostly cancelled ones.
- **902 were recovered** by taking the date from the linked contract (`contracts.dateSigned`, joined on `main_ocid` and `awardID = awards.id`). `dateSigned` is the day the contract was signed, not the award date, so it is used as a documented fallback.
- **1,728 remain undated** and are reported on their own line (about 280.5 billion NGN), not hidden.

### 3.2 Impossible and placeholder dates

- **9 awards carry future dates** that cannot be real: 2027 (1), 2028 (5), 2029 (1), 2033 (1) and 2922 (1). They are excluded from yearly totals and reported separately.
- **131 awards are dated exactly `2001-01-01`**, the same date to the second on unrelated awards. This looks like a default value written when the real date was missing, so it is treated as unreliable.
- Years 2005 to 2016 contain only 1 to 22 awards each. Volume starts in 2017 (253 awards) and begins in earnest in 2018 (1,076 awards), which looks like the portal's rollout, not real changes in spending.

### 3.3 Analysis window (2018 to 2026)

The window starts in 2018 because that is the first year with real volume. Starting later would have discarded about a third of the awards (2018 to 2020 hold 5,744). Everything before 2018 is excluded and reported.

**Reconciliation of all 17,431 awards:**

| Group                                    | Awards     |
| ---------------------------------------- | ---------- |
| Dated 2018 to 2026 (analysis window)     | 15,260     |
| Dated before 2018 (sparse, placeholder)  | 434        |
| Impossible future dates (2027 and later) | 9          |
| No date                                  | 1,728      |
| **Total**                                | **17,431** |

**Grand total of award value in the window: 4,393,777,427,484.15 NGN.** This is the denominator for every share in the project. It includes awards that have no supplier name.

### 3.4 Missing supplier names

934 awards with a buyer name have no supplier name (about 247 billion NGN, about 5.6% of the grand total, spread across 72 agencies). They are excluded from vendor rankings and are a transparency gap in the published data.

### 3.5 Other data issues

- **Vendor names are free text** with inconsistent formats (bracketed ID prefixes, quotation marks, trailing commas, `M/S`, `& Co`), so one company can appear under several spellings.
- **One buyer is named `TEST MINISTRY - NOCOPO`**, which looks like a test entry in production data. It is kept and flagged. Its nature is not verified.
- **At least one agency name has a character-encoding fault** from the source export (Hadejia-Jama'are RBDA).
- **The `tender_procurementMethod` field has no variety** among awarded records (see Q6) and has blank values elsewhere in `main`.
- **Payments have no date column**, so the date window cannot be applied to payment questions (Q9, Q13, Q15).

---

## 4. Questions, methods and findings

| #   | Question                                   | Main techniques                                             |
| --- | ------------------------------------------ | ----------------------------------------------------------- |
| Q1  | Award value by year                        | `GROUP BY`, text date functions                             |
| Q2  | Top 20 vendors and share of spending       | joins, share against a grand total                          |
| Q3  | Top 10 agencies per year                   | `ROW_NUMBER() OVER (PARTITION BY ...)` in a bracketed query |
| Q4  | Monthly trend and peak month per year      | month grouping, ranking                                     |
| Q5  | Blank or vague descriptions                | `NULL` handling, `LEN`                                      |
| Q6  | Awards by procurement method               | join, `AVG`                                                 |
| Q7  | Days from tender start to award, by agency | `DATEDIFF`, `TRY_CAST`, plausibility filter                 |
| Q8  | Vendors winning in multiple agencies       | `COUNT(DISTINCT)`, `HAVING`                                 |
| Q9  | Payments to individual-looking payees      | `NOT LIKE` name screen                                      |
| Q10 | December vs other months                   | `CASE` grouping                                             |
| Q11 | Top 3 vendors per agency per year          | `DENSE_RANK() OVER (PARTITION BY ...)`                      |
| Q12 | Running total and month-over-month change  | `SUM() OVER`, `LAG`                                         |
| Q13 | Payments above contract value              | payments joined to contracts, `HAVING`                      |
| Q14 | Split awards just under a threshold        | grouping on vendor, agency and month                        |
| Q15 | Paid payees with no matching vendor        | `LEFT JOIN ... IS NULL`, name normalization                 |

### Q1. Total award value by year

| Year | Awards | Value (NGN)          |
| ---- | ------ | -------------------- |
| 2018 | 1,076  | about 286.8 billion  |
| 2019 | 2,087  | about 789.2 billion  |
| 2020 | 2,581  | about 158.8 billion  |
| 2021 | 3,132  | about 203.2 billion  |
| 2022 | 2,806  | about 1.661 trillion |
| 2023 | 2,391  | about 432.3 billion  |
| 2024 | 1,145  | about 858.8 billion  |
| 2025 | 41     | about 3.6 billion    |
| 2026 | 1      | 29 million           |

- **2022 is dominated by one award** of about 1.004 trillion NGN (see Q2). Without it, 2022 would be about 657 billion.
- **Coverage thins after 2024** (41 awards in 2025, one in 2026), most likely publication lag and not fewer awards.
- Q1b to Q1d report the awards outside the window (before 2018, future dates, no date).

### Q2. Top vendors and share of all spending

Shares are out of 4,393,777,427,484.15 NGN. Awards with no supplier name are excluded from the ranking.

| Vendor                         | Awards | Share  |
| ------------------------------ | ------ | ------ |
| M/S Turaki Trading Company Ltd | 1      | 22.85% |
| Insil Services Ltd             | 3      | 4.92%  |
| Lemaco Engineering Ltd         | 2      | 4.79%  |
| L.B. Atake Nig. Ltd            | 1      | 3.96%  |
| JNCI International Limited     | 18     | 2.76%  |

- The **top 10 named vendors hold about 47.8%** of award value, and most won only one to three awards, so the ranking is driven by a few very large single awards.
- **The largest award (award id 19212, dated 2022-08-09, status active)** is for the construction of a new specialised warehouse and store in Gwagwa (Ward 3). Its value, 1,004,166,666,735.23 NGN, is identical in the award and the linked contract, and it is about 700 times larger than neighbouring awards from the same source. It is kept in the data and reported as **a very large single award that could not be independently verified**. It is not labelled an error.

### Q3. Top 10 agencies per year

One ranking query returns 10 agencies for each year from 2018 to 2025 (81 rows in total, since 2026 has one award). The Federal Ministry of Works & Housing is rank 1 in both 2018 (about 227.3 billion NGN) and 2019 (about 707.3 billion, roughly **90% of all award value in 2019**). Q3b gives the overall top 10 for the whole window.

### Q4. Monthly trend and peak month per year

Q4a lists monthly totals (about 95 months have awards). Q4b gives the peak month of each year: 2018-07, 2019-11, 2020-11, 2021-09, **2022-08**, 2023-03 and 2024-05. The 2022 peak (about 1.06 trillion NGN) is driven by the single award dated 2022-08-09.

### Q5. Blank or vague descriptions

- **Blank (Q5a):** 4,643 awards (about 30% of the 15,260 in the window) have no description. They are worth 357,959,774,223 NGN, which is only **8.15% of the total value**, so the undescribed awards tend to be smaller. All blanks are `NULL`; there are no empty strings.
- **Vague (Q5b):** descriptions of **10 characters or fewer** are treated as vague. The cutoff is a judgment call, chosen after looking at the data: at 5 characters the text is bare labels (`WORKS`, `GOODS`, `DRUGS`), while by 15 characters it names an item (`SUPPLY OF DRUGS`, `UTILITY VEHICLE`).

### Q6. Awards by procurement method

Every award in the window (15,260) is labelled `open`, with an average value of about 287.9 million NGN. No restricted, selective or direct awards exist in the field, so the methods cannot be compared. The field has blank values in `main` outside the awarded records.

### Q7. Days from tender start to award, by agency

- Only **8,181 of 15,260 awards (about 54%)** have a tender start date.
- Raw gaps include impossible values: **-3,253 days** (award about 9 years before its tender opened) and **7,855 days** (about 21 years, consistent with a placeholder start date). The raw average (129 days) is not reliable.
- Gaps are kept only if between **0 and 365 days**: **7,700 awards** remain, with an average of **105 days**. 481 awards (about 5.9% of those with a start date) were excluded. The result covers about half of all awards.
- By agency (208 agencies, ordered by number of awards): Border Communities Development Agency 531 awards, 147 days; FIRS 474 awards, 62 days; Federal Ministry of Works & Housing HQTRS 455 awards, 178 days; **Federal Capital Territory Administration 452 awards, 244 days**; UBE Commission 287 awards, 75 days; Ogun/Osun RBDA 275 awards, 58 days. Averages for agencies with only a few awards are less reliable.

### Q8. Vendors winning in multiple agencies

**1,042 of about 9,565 named vendors (about 11%)** won awards from two or more agencies. The widest reach: Diamond Leeds Ltd (18 awards, 11 agencies), Pekamol Ventures Nigeria Limited (10 agencies), Prezgreel Investment Limited (9), Elizade Nigeria Ltd (8), Kojo Motors (8) and Galaxy Backbone Ltd (7).
Winning from many agencies is not unusual by itself. Vendors who sell things every agency needs (vehicles, IT) naturally serve many buyers. Spelling variants of one company are counted as separate vendors, so the numbers may understate reach.

### Q9. Payments to individual-looking payees

Payees whose names contain **none** of a list of company words (`LTD`, `LIMITED`, `PLC`, `NIGERIA`, `VENTURES`, `GLOBAL`, `INVESTMENT`, `CONSTRUCTION`, `INTERNATIONAL`, `COMPANY`, `SERVICES`, `ENTERPRISES`, `AGENCY`, `CONSULTANTS`, `M/S`, `& CO`, `CONSULTS`) are screened as possible individuals.

- Overall: **860 payments (about 6.3% of the 13,629 payment rows) worth about 95.9 billion NGN**.
- **This is an upper bound, not a count of individuals.** Many survivors are firms named after people (`M/S ...`, `... & Co`), so the name pattern cannot reliably separate a person from a firm.
- Payment rows with a blank payee name exist and are excluded from the 860 (they are in the 13,629 total).
- The query groups by `payee_name`. Group by `payer_name` instead to see the figures by paying agency (MDA).
- Payments have no date, so the 2018 to 2026 window does not apply.

### Q10. December vs other months

Compares the number and value of awards in December with all other months. December is one month in twelve, so an even spread would put about 8.3% of awards in December. A December share well above that suggests a year-end rush.

### Q11. Top 3 vendors per agency per year

`DENSE_RANK` within each agency and year. Tied vendors share a rank, so a year can show more than three rows. The result is long; filter on one agency to inspect it.

### Q12. Running total and month-over-month change per agency

- The cumulative total uses `ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW`, because dates are stored as text and a range frame failed.
- The percentage change is calculated **only between consecutive calendar months** (month number = year x 12 + month) and is `NULL` where a month is missing. This avoids comparing a month with one several months earlier.
- 2,081 agency-month rows. Checked on one agency: consecutive months show a change, gaps show `NULL`, and a month with a zero value shows -100%.

### Q13. Payments above contract value

For each vendor and contract, total payments are compared with the contract value (`contracts_id` and `main_ocid` link payments to contracts). A hit is a flag to check, not proof of overpayment.

### Q14. Split awards just under a threshold

Looks for the same vendor and agency with two or more awards just under a value limit within the same calendar month.

- The threshold used (45 to 49.99 million NGN) is a **placeholder**, not an official limit. Replace it with the limit being tested.
- "Within 30 days" is approximated as "the same calendar month", because the payments table has no date and awards are used instead.

### Q15. Paid payees with no matching vendor

There is no separate treasury table in this database, so payees in the payments table are compared with vendor names in `awards_suppliers`, after normalizing both (upper case, trimmed spaces). Payees with no match are listed with their payments and value. Different spellings of the same company will appear as unmatched, so the list is an upper bound.

---

## 5. Limitations

- Open contracting data is only as complete as what agencies publish. About half of the awards have no tender start date, 15% had no award date, and some awards have no supplier name.
- Dates, vendor names and payee names are free text with inconsistencies, so spelling variants split totals.
- Values are as published. Unusual values (such as the largest single award) are flagged but not corrected.
- Name-pattern and threshold screens (Q9, Q14, Q15) are heuristics. They produce leads to check, not conclusions.

