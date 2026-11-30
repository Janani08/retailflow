-- RetailFlow: optional Snowflake investigation and validation queries.
-- Select and run ONLY the check(s) you need after creating/loading objects.
-- Every example is READ-ONLY. Queries are commented out by default.
-- For CI-built models, use schema RETAILFLOW_CI. If local dbt uses DBT_DEV,
-- replace RETAILFLOW_CI with your actual target schema as appropriate.
-- Snowflake's own dbt tests remain under retailflow_dbt/tests/.

-- 01. Preliminary profiling of the original manually loaded RAW.SALES.
--     Its SOURCE_YEAR may be unpopulated (historical limitation).
/*
SELECT
    COUNT(*) AS total_rows,
    COUNT(DISTINCT INVOICE) AS unique_invoices,
    COUNT(DISTINCT STOCK_CODE) AS unique_products,
    COUNT_IF(CUSTOMER_ID IS NULL) AS missing_customers,
    COUNT_IF(QUANTITY < 0) AS negative_quantities,
    MIN(INVOICE_DATE) AS earliest_date,
    MAX(INVOICE_DATE) AS latest_date,
    COUNT_IF(SOURCE_YEAR IS NULL) AS missing_source_year
FROM RETAILFLOW_DB.RAW.SALES;

SELECT
    MIN(INVOICE_DATE) AS earliest_date,
    MAX(INVOICE_DATE) AS latest_date,
    COUNT(*) AS total_rows
FROM RETAILFLOW_DB.RAW.SALES
WHERE INVOICE_DATE >= '2010-12-01'
  AND INVOICE_DATE < '2011-01-01';
*/

-- 02. Historical attribute / invoice-id conflict profiling.
--     Use cleaned CI staging; cross-period overlap may already be excluded.
/*
SELECT 'PRODUCT_TIMESTAMP_CONFLICTS' AS check_name, COUNT(*) AS affected_keys
FROM (
    SELECT product_id, invoice_date
    FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES
    WHERE product_id IS NOT NULL
    GROUP BY product_id, invoice_date
    HAVING COUNT(DISTINCT product_description) > 1
)
UNION ALL
SELECT 'CUSTOMER_TIMESTAMP_CONFLICTS', COUNT(*)
FROM (
    SELECT customer_id, invoice_date
    FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES
    WHERE customer_id IS NOT NULL
    GROUP BY customer_id, invoice_date
    HAVING COUNT(DISTINCT country) > 1
)
UNION ALL
SELECT 'CROSS_PERIOD_INVOICE_IDS', COUNT(*)
FROM (
    SELECT invoice_id
    FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES
    WHERE invoice_id IS NOT NULL
    GROUP BY invoice_id
    HAVING COUNT(DISTINCT source_year) > 1
);
*/

-- 03. Overlapping invoice IDs; diagnostic for a staging version with both
--     periods present (pre-dedup / alternate staging), not proof of final overlap.
/*
WITH invoice_periods AS (
    SELECT invoice_id, source_year,
           MIN(invoice_date) AS first_date,
           MAX(invoice_date) AS last_date,
           COUNT(*) AS transaction_lines
    FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES
    WHERE invoice_id IS NOT NULL
    GROUP BY invoice_id, source_year
),
overlapping_ids AS (
    SELECT invoice_id
    FROM invoice_periods
    GROUP BY invoice_id
    HAVING COUNT(*) > 1
)
SELECT p.invoice_id, p.source_year, p.first_date, p.last_date, p.transaction_lines
FROM invoice_periods p
JOIN overlapping_ids o ON p.invoice_id = o.invoice_id
ORDER BY p.invoice_id, p.source_year
LIMIT 20;
*/

-- 04. Compare contents of invoices appearing in both periods.
--     Expect no overlaps after the current staging source-priority rule.
--     To reproduce the ORIGINAL investigation, use a pre-dedup dataset.
/*
WITH overlapping AS (
    SELECT invoice_id
    FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES
    WHERE invoice_id IS NOT NULL
    GROUP BY invoice_id
    HAVING COUNT(DISTINCT source_year) > 1
),
line_counts AS (
    SELECT s.invoice_id, s.source_year, s.product_id,
           s.product_description, s.quantity, s.invoice_date,
           s.unit_price, s.customer_id, s.country,
           COUNT(*) AS occurrences
    FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES s
    JOIN overlapping o ON s.invoice_id = o.invoice_id
    GROUP BY ALL
),
differences AS (
    SELECT *
    FROM line_counts
    PIVOT (
        SUM(occurrences)
        FOR source_year IN (
            '2009-2010' AS old_file,
            '2010-2011' AS new_file
        )
    )
)
SELECT
    COUNT_IF(COALESCE(old_file, 0) <> COALESCE(new_file, 0))
        AS differing_line_groups,
    COUNT(*) AS total_line_groups
FROM differences;
*/

-- 05. Transaction baseline and Vault-integrated reporting reconciliation.
--     Reference (previously observed): count 1,044,848;
--     net 18,909,762.10; gross 20,533,741.90.
/*
SELECT 'STAGING' AS layer, COUNT(*) AS transaction_lines,
       SUM(line_amount) AS net_sales,
       SUM(CASE WHEN NOT is_cancellation AND quantity > 0 AND unit_price >= 0
                THEN line_amount ELSE 0 END) AS gross_sales
FROM RETAILFLOW_DB.RETAILFLOW_CI.STG_SALES
UNION ALL
SELECT 'VAULT_REPORTING', COUNT(*), SUM(line_amount),
       SUM(CASE WHEN NOT is_cancellation AND quantity > 0 AND unit_price >= 0
                THEN line_amount ELSE 0 END)
FROM RETAILFLOW_DB.RETAILFLOW_CI.INT_VAULT_SALES;
*/

-- 06. Satellite version-key uniqueness.
/*
SELECT 'CUSTOMER' AS satellite, COUNT(*) AS total_versions,
       COUNT(DISTINCT CUSTOMER_VERSION_HK) AS unique_versions,
       COUNT(*) - COUNT(DISTINCT CUSTOMER_VERSION_HK) AS duplicate_versions
FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_CUSTOMER
UNION ALL
SELECT 'PRODUCT', COUNT(*), COUNT(DISTINCT PRODUCT_VERSION_HK),
       COUNT(*) - COUNT(DISTINCT PRODUCT_VERSION_HK)
FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_PRODUCT
UNION ALL
SELECT 'INVOICE', COUNT(*), COUNT(DISTINCT INVOICE_VERSION_HK),
       COUNT(*) - COUNT(DISTINCT INVOICE_VERSION_HK)
FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_INVOICE;
*/

-- 07. Product Satellite timestamp conflicts; 18 observed in this dataset.
/*
SELECT COUNT(*) AS conflicting_product_timestamps
FROM (
    SELECT product_hk, effective_from
    FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_PRODUCT
    GROUP BY product_hk, effective_from
    HAVING COUNT(DISTINCT hashdiff) > 1
);

SELECT product_hk, effective_from,
       COUNT(*) AS version_count,
       LISTAGG(DISTINCT product_description, ' | ')
           WITHIN GROUP (ORDER BY product_description) AS descriptions
FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_PRODUCT
GROUP BY product_hk, effective_from
HAVING COUNT(DISTINCT hashdiff) > 1
ORDER BY effective_from
LIMIT 5;
*/

-- 08. Incremental rerun stability: run this before and after an unchanged dbt
--     build. Compare counts; equal counts alone do not prove all history cases.
/*
SELECT 'CUSTOMER' AS satellite, COUNT(*) AS version_count
FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_CUSTOMER
UNION ALL
SELECT 'PRODUCT', COUNT(*) FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_PRODUCT
UNION ALL
SELECT 'INVOICE', COUNT(*) FROM RETAILFLOW_DB.RETAILFLOW_CI.SAT_INVOICE;
*/

-- 09. Audit outcomes and latest errors.
/*
SELECT file_name, status, COUNT(*) AS attempts,
       SUM(rows_loaded) AS total_rows_loaded,
       MAX(attempted_at) AS last_attempt
FROM RETAILFLOW_DB.RAW.INGESTION_AUDIT
GROUP BY file_name, status
ORDER BY file_name, status;

SELECT file_name, status, error_message
FROM RETAILFLOW_DB.RAW.INGESTION_AUDIT
ORDER BY attempted_at DESC
LIMIT 3;
*/

-- 10. Historical COPY events; requires account usage permissions.
--     ACCOUNT_USAGE views can have latency, and COPY history is not permanent.
/*
SELECT file_name, status, row_count, last_load_time
FROM SNOWFLAKE.ACCOUNT_USAGE.COPY_HISTORY
WHERE table_catalog_name = 'RETAILFLOW_DB'
  AND table_schema_name = 'RAW'
  AND table_name = 'SALES_INGEST_TEST'
ORDER BY last_load_time DESC;
*/

-- 11. Raw row count after reruns (previously observed: 1,067,371).
/*
SELECT COUNT(*) AS raw_transaction_count
FROM RETAILFLOW_DB.RAW.SALES_INGEST_TEST;
*/
