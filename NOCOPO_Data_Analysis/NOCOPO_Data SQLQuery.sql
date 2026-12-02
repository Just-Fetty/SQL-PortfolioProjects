USE NOCOPO_Data;

--Row count for every imported table
SELECT 'awards' AS table_name, COUNT(*) AS row_count FROM awards
UNION ALL SELECT 'awards_suppliers', COUNT(*) FROM awards_suppliers
UNION ALL SELECT 'contracts', COUNT(*) FROM contracts
UNION ALL SELECT 'contracts_implementation_milestones', COUNT(*) FROM contracts_implementation_milestones
UNION ALL SELECT 'contracts_implementation_transactions', COUNT(*) FROM contracts_implementation_transactions
UNION ALL SELECT 'contracts_items', COUNT(*) FROM contracts_items
UNION ALL SELECT 'contracts_milestones', COUNT(*) FROM contracts_milestones
UNION ALL SELECT 'main', COUNT(*) FROM main
UNION ALL SELECT 'parties', COUNT(*) FROM parties
UNION ALL SELECT 'planning_milestones', COUNT(*) FROM planning_milestones
UNION ALL SELECT 'tender_items', COUNT(*) FROM tender_items
UNION ALL SELECT 'tender_milestones', COUNT(*) FROM tender_milestones

--List every column in the key tables
SELECT TABLE_NAME, COLUMN_NAME
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_NAME IN ('MAIN', 'PARTIES', 'AWARDS', 'AWARDS_SUPPLIERS', 'CONTRACTS', 'CONTRACTS_IMPLEMENTATION_TRANSACTIONS')
ORDER BY TABLE_NAME, ORDINAL_POSITION;

-- Check: row count and any dates or amounts that failed conversion
SELECT COUNT(*) AS total_rows,
       SUM(CASE WHEN award_date IS NULL THEN 1 ELSE 0 END) AS bad_dates,
       SUM(CASE WHEN value_amount IS NULL THEN 1 ELSE 0 END) AS bad_amounts
FROM dbo.v_awards;

-- Check: how many awards have no date at all
SELECT COUNT(*) AS blank_dates
FROM awards
WHERE [date] IS NULL OR [date] = '';

-- Check: status of the awards that have no date
SELECT status, COUNT(*) AS n
FROM awards
WHERE [DATE] IS NULL
GROUP BY status;

-- Check: undated awards that have a contract with a signed date
SELECT COUNT(*) AS recoverable
FROM awards
JOIN contracts
ON contracts.main_ocid = awards.main_ocid AND contracts.awardID = awards.id
WHERE awards.[date] IS NULL AND contracts.dateSigned IS NOT NULL;

-- Check: number of distinct awards that can be recovered
SELECT COUNT(DISTINCT awards.id) AS recoverable_awards
FROM awards
JOIN contracts
ON contracts.main_ocid = awards.main_ocid AND contracts.awardID = awards.id
WHERE awards.[date] IS NULL AND contracts.dateSigned IS NOT NULL;

-- Check: blank dates in awards_clean
SELECT COUNT(*) AS blank_dates
FROM dbo.awards_clean
WHERE [date] IS NULL;

-- Update the recoverable 902 awards dates
UPDATE awards_clean
SET awards_clean.[date] = contracts.[dateSigned]
FROM awards_clean
JOIN contracts
ON contracts.main_ocid = awards_clean.main_ocid AND contracts.awardID = awards_clean.id
WHERE awards_clean.[date] IS NULL AND contracts.dateSigned IS NOT NULL;

-- Q1: Total award value by year (2018-2026)
SELECT (LEFT([DATE], 4)) AS award_year,
       COUNT(*) AS awards,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
WHERE [date] >= '2018-01-01' AND [date] <='2026-12-31'
GROUP BY (LEFT([DATE], 4))
ORDER BY award_year

-- Q1b: Awards dated before 2018
SELECT (LEFT([DATE], 4)) AS award_year,
       COUNT(*) AS awards,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
WHERE [date] < '2018-01-01'
GROUP BY (LEFT([DATE], 4))
ORDER BY award_year

-- Q1c: Awards with future impossible dates 
SELECT (LEFT([DATE], 4)) AS award_year,
       COUNT(*) AS awards,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
WHERE [date] > '2026-12-31'
GROUP BY (LEFT([DATE], 4))
ORDER BY award_year

-- Q1d: Awards with no dates (NULL)
SELECT (LEFT([DATE], 4)) AS award_year,
       COUNT(*) AS awards,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
WHERE [date] IS NULL
GROUP BY (LEFT([DATE], 4))
ORDER BY award_year


-- Q2: Top 20 vendors by total award value and their share of all spending
SELECT TOP 20 name AS vendors,
       COUNT(*) AS awards,    
       SUM(value_amount) AS total_value_NGN,
       SUM(value_amount) * 100 / 4393777427484.15 AS share_percent
FROM NOCOPO_Data.dbo.awards_clean
JOIN NOCOPO_Data.dbo.awards_suppliers
ON awards_suppliers.main_id = awards_clean.main_id
AND awards_suppliers.awards_id = awards_clean.id
WHERE [date] >= '2018-01-01' AND [date] <='2026-12-31' AND  name IS NOT NULL
GROUP BY name
ORDER BY total_value_NGN DESC


-- Q3: Top 10 MDAs by total award value per year
SELECT *
FROM (
       SELECT buyer_name AS MDAs, LEFT(awards_clean.[date], 4) AS award_year,
       ROW_NUMBER() OVER (PARTITION BY LEFT(awards_clean.[date], 4) ORDER BY SUM(value_amount) DESC) AS rank_in_year,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
JOIN NOCOPO_Data.dbo.main
ON awards_clean.main_ocid = main.ocid
WHERE awards_clean.[date] >= '2018-01-01'  AND awards_clean.[date] <='2026-12-31' AND  buyer_name IS NOT NULL
GROUP BY LEFT(awards_clean.[date], 4), buyer_name) AS ranked_mdas
WHERE rank_in_year <= 10
ORDER BY award_year, rank_in_year

-- Q3b Top 10 MDAs overall (2018-2026)
SELECT TOP 10 buyer_name AS MDAs,   
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
JOIN NOCOPO_Data.dbo.main
ON awards_clean.main_ocid = main.ocid
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <='2026-12-31' AND  buyer_name IS NOT NULL
GROUP BY buyer_name
ORDER BY total_value_NGN DESC


-- Q4: Monthly award value trend and the peak month in each year
-- Q4a: Monthly award trend
SELECT LEFT(awards_clean.[date], 7) AS award_month,  
       SUM(value_amount) AS monthly_value
FROM NOCOPO_Data.dbo.awards_clean
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <='2026-12-31'
GROUP BY LEFT(awards_clean.[date], 7)
ORDER BY award_month

-- Q4b: Peak month in each year
SELECT award_year, award_month, total_value_NGN
FROM (
       SELECT LEFT(awards_clean.[date], 4) AS award_year, LEFT(awards_clean.[date], 7) AS award_month,
       ROW_NUMBER() OVER (PARTITION BY LEFT(awards_clean.[date], 4) ORDER BY SUM(value_amount) DESC) AS rank_in_year,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
WHERE awards_clean.[date] >= '2018-01-01'  AND awards_clean.[date] <='2026-12-31'
GROUP BY (LEFT(awards_clean.[date], 7)), LEFT(awards_clean.[date], 4)) AS ranked_months
WHERE rank_in_year = 1
ORDER BY award_year


-- Q5: Awards with blank or vague descriptions (count, total value, share)
-- Q5a: Blank descriptions
SELECT
      COUNT (*) AS vague_awards,
      SUM(value_amount) AS total_value_NGN,
      SUM(value_amount) * 100 / 4393777427484.15 AS share
FROM NOCOPO_Data.dbo.awards_clean
WHERE [date] >= '2018-01-01' AND [date] <='2026-12-31' AND (awards_clean.description IS NULL OR description = '')

-- Q5b: Vague descriptions
SELECT description, LEN(description) AS descriptions_length,
       COUNT (*) AS awards
FROM NOCOPO_Data.dbo.awards_clean
WHERE [date] >= '2018-01-01' AND [date] <='2026-12-31' AND awards_clean.description IS NOT NULL
AND LEN(description) <= 10
GROUP BY description, LEN(description)
ORDER BY LEN(description)


-- Q6: Contracts by procurement method(open vs. restricted vs. direct) and average value
SELECT tender_ProcurementMethod,
       COUNT (*) AS contracts,    
       AVG(value_amount) AS average_value_NGN
FROM NOCOPO_Data.dbo.main
JOIN NOCOPO_Data.dbo.awards_clean
ON awards_clean.main_ocid = main.ocid
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <='2026-12-31'  AND (tender_ProcurementMethod = 'open')
GROUP BY tender_ProcurementMethod


-- Q7: Average days from tender publication to contract award, by MDA
SELECT buyer_name AS MDAs,   
       COUNT(*) AS awards_with_days,
       AVG(DATEDIFF(DAY,
       TRY_CAST(LEFT(main.tender_tenderPeriod_startDate, 10) AS DATE),
       TRY_CAST(LEFT(awards_clean.[date], 10) AS DATE))) AS average_days
FROM NOCOPO_Data.dbo.awards_clean
JOIN NOCOPO_Data.dbo.main
ON awards_clean.main_ocid = main.ocid
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <='2026-12-31' AND (main.tender_tenderPeriod_startDate IS NOT NULL) 
AND (DATEDIFF(DAY,
       TRY_CAST(LEFT(main.tender_tenderPeriod_startDate, 10) AS DATE),
       TRY_CAST(LEFT(awards_clean.[date], 10) AS DATE))) BETWEEN 0 AND 365
GROUP BY buyer_name
ORDER BY awards_with_days DESC


-- Q8: Vendors that won contracts in multiple MDAs (cross-MDA concentration)
SELECT name AS vendors,
       COUNT(*) AS awards,  
       COUNT(DISTINCT buyer_name) AS agencies,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
JOIN NOCOPO_Data.dbo.awards_suppliers ON awards_suppliers.main_ocid = awards_clean.main_ocid
AND awards_suppliers.awards_id = awards_clean.id
JOIN NOCOPO_Data.dbo.main ON awards_clean.main_ocid = main.ocid
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <='2026-12-31' AND (buyer_name IS NOT NULL) AND (name IS NOT NULL)
GROUP BY name
HAVING  COUNT(DISTINCT buyer_name) >= 2
ORDER BY agencies DESC


-- Q9: Payments to individual-looking accounts (name pattern matching) by MDA
SELECT payee_name,
COUNT (*) AS payments,
SUM(TRY_CAST(value_amount AS DECIMAL(20,2))) AS total_value_NGN
FROM NOCOPO_Data.dbo.contracts_implementation_transactions
WHERE payee_name IS NOT NULL AND payee_name NOT LIKE '%LTD%'
AND payee_name NOT LIKE '%LIMITED%'
AND payee_name NOT LIKE '%PLC%'
AND payee_name NOT LIKE '%NIGERIA%'
AND payee_name NOT LIKE '%VENTURES%'
AND payee_name NOT LIKE '%GLOBAL%'
AND payee_name NOT LIKE '%INVESTMENT%'
AND payee_name NOT LIKE '%CONSTRUCTION%'
AND payee_name NOT LIKE '%INTERNATIONAL%'
AND payee_name NOT LIKE '%COMPANY%'
AND payee_name NOT LIKE '%SERVICES%'
AND payee_name NOT LIKE '%ENTERPRISES%'
AND payee_name NOT LIKE '%AGENCY%'
AND payee_name NOT LIKE '%CONSULTANTS%'
AND payee_name NOT LIKE '%M/S%'
AND payee_name NOT LIKE '%& CO%'
AND payee_name NOT LIKE '%CONSULTS%'
GROUP BY payee_name
ORDER BY payments DESC


-- Q10: Contracts awarded in December vs. other months (year-end rush)
SELECT CASE WHEN SUBSTRING(awards_clean.[date], 6, 2) = '12' THEN 'December' ELSE 'Other months' END AS month_group,
       COUNT(*) AS awards,
       SUM(value_amount) AS total_value_NGN,
       COUNT(*) * 100.0 / 15260 AS share_of_awards_percent
FROM NOCOPO_Data.dbo.awards_clean
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <= '2026-12-31'
GROUP BY CASE WHEN SUBSTRING(awards_clean.[date], 6, 2) = '12' THEN 'December' ELSE 'Other months' END


-- Q11: Rank vendors within each MDA per year using DENSE_RANK, top 3 only
SELECT MDAs, award_year, vendors, total_value_NGN, vendor_rank
FROM (
    SELECT buyer_name AS MDAs,
           LEFT(awards_clean.[date], 4) AS award_year,
           name AS vendors,
           SUM(value_amount) AS total_value_NGN,
           DENSE_RANK() OVER (PARTITION BY buyer_name, LEFT(awards_clean.[date], 4) ORDER BY SUM(value_amount) DESC) AS vendor_rank
    FROM NOCOPO_Data.dbo.awards_clean
    JOIN NOCOPO_Data.dbo.awards_suppliers ON awards_suppliers.main_ocid = awards_clean.main_ocid
    AND awards_suppliers.awards_id = awards_clean.id
    JOIN NOCOPO_Data.dbo.main ON awards_clean.main_ocid = main.ocid
    WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <= '2026-12-31'
    AND buyer_name IS NOT NULL AND name IS NOT NULL
    GROUP BY buyer_name, LEFT(awards_clean.[date], 4), name
) AS ranked_vendors
WHERE vendor_rank <= 3
ORDER BY MDAs, award_year, vendor_rank


-- Q12: Cumulative spending per MDA and month-over-month % change (LAG)
SELECT MDAs, award_month, monthly_value_NGN, cumulative_value_NGN, previous_value_NGN,
       CASE WHEN month_number - previous_month_number = 1 AND previous_value_NGN <> 0
            THEN (CAST(monthly_value_NGN AS FLOAT) - CAST(previous_value_NGN AS FLOAT)) * 100.0 / CAST(previous_value_NGN AS FLOAT)
       END AS month_change_percent
FROM (
    SELECT buyer_name AS MDAs,
           LEFT(awards_clean.[date], 7) AS award_month,
           MIN(CAST(LEFT(awards_clean.[date], 4) AS INT) * 12 + CAST(SUBSTRING(awards_clean.[date], 6, 2) AS INT)) AS month_number,
           SUM(value_amount) AS monthly_value_NGN,
           SUM(SUM(value_amount)) OVER (PARTITION BY buyer_name ORDER BY LEFT(awards_clean.[date], 7) ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_value_NGN,
           LAG(SUM(value_amount)) OVER (PARTITION BY buyer_name ORDER BY LEFT(awards_clean.[date], 7)) AS previous_value_NGN,
           LAG(MIN(CAST(LEFT(awards_clean.[date], 4) AS INT) * 12 + CAST(SUBSTRING(awards_clean.[date], 6, 2) AS INT))) OVER (PARTITION BY buyer_name ORDER BY LEFT(awards_clean.[date], 7)) AS previous_month_number
    FROM NOCOPO_Data.dbo.awards_clean
    JOIN NOCOPO_Data.dbo.main ON awards_clean.main_ocid = main.ocid
    WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <= '2026-12-31'
    AND buyer_name IS NOT NULL
    GROUP BY buyer_name, LEFT(awards_clean.[date], 7)
) AS monthly_totals
ORDER BY MDAs, award_month


-- Q13: Vendors whose payments exceed their contract award value (overpayment flag)
SELECT contracts_implementation_transactions.payee_name AS vendors,
       contracts.main_ocid,
       contracts.id AS contract_id,
       TRY_CAST(contracts.value_amount AS DECIMAL(20,2)) AS contract_value_NGN,
       SUM(TRY_CAST(contracts_implementation_transactions.value_amount AS DECIMAL(20,2))) AS amount_paid_NGN
FROM NOCOPO_Data.dbo.contracts_implementation_transactions
JOIN NOCOPO_Data.dbo.contracts ON contracts_implementation_transactions.contracts_id = contracts.id
AND contracts_implementation_transactions.main_ocid = contracts.main_ocid
WHERE contracts_implementation_transactions.payee_name IS NOT NULL
GROUP BY contracts_implementation_transactions.payee_name, contracts.main_ocid, contracts.id, contracts.value_amount
HAVING SUM(TRY_CAST(contracts_implementation_transactions.value_amount AS DECIMAL(20,2))) > TRY_CAST(contracts.value_amount AS DECIMAL(20,2))
ORDER BY amount_paid_NGN DESC


-- Q14: Split-award detection: same vendor, same MDA, multiple payments just under a threshold within 30 days
SELECT name AS vendors,
       buyer_name AS MDAs,
       LEFT(awards_clean.[date], 7) AS award_month,
       COUNT(*) AS awards_just_under,
       SUM(value_amount) AS total_value_NGN
FROM NOCOPO_Data.dbo.awards_clean
JOIN NOCOPO_Data.dbo.awards_suppliers ON awards_suppliers.main_ocid = awards_clean.main_ocid
AND awards_suppliers.awards_id = awards_clean.id
JOIN NOCOPO_Data.dbo.main ON awards_clean.main_ocid = main.ocid
WHERE awards_clean.[date] >= '2018-01-01' AND awards_clean.[date] <= '2026-12-31'
AND awards_clean.value_amount BETWEEN 45000000 AND 49999999.99
AND name IS NOT NULL AND buyer_name IS NOT NULL
GROUP BY name, buyer_name, LEFT(awards_clean.[date], 7)
HAVING COUNT(*) >= 2
ORDER BY awards_just_under DESC


-- Q15: Match vendors names accross treasury and procurement tables (normalized names), then list paid vendors with no procurement record
SELECT contracts_implementation_transactions.payee_name AS payees,
       COUNT(*) AS payments,
       SUM(TRY_CAST(contracts_implementation_transactions.value_amount AS DECIMAL(20,2))) AS total_paid_NGN
FROM NOCOPO_Data.dbo.contracts_implementation_transactions
LEFT JOIN NOCOPO_Data.dbo.awards_suppliers ON UPPER(LTRIM(RTRIM(contracts_implementation_transactions.payee_name))) = UPPER(LTRIM(RTRIM(awards_suppliers.name)))
WHERE contracts_implementation_transactions.payee_name IS NOT NULL
AND awards_suppliers.name IS NULL
GROUP BY contracts_implementation_transactions.payee_name
ORDER BY total_paid_NGN DESC