-- RetailFlow: foundational Snowflake objects.
-- Run once (and safely rerun) using a role with object-creation privileges.
-- This script prepares infrastructure; it does NOT ingest records.
-- After preparing source CSVs, use upload_to_stage.py for both source periods.
-- CI-specific objects and grants are maintained in sql/ci_setup.sql.

CREATE DATABASE IF NOT EXISTS RETAILFLOW_DB;

CREATE SCHEMA IF NOT EXISTS RETAILFLOW_DB.RAW;
CREATE SCHEMA IF NOT EXISTS RETAILFLOW_DB.DATA_VAULT;
CREATE SCHEMA IF NOT EXISTS RETAILFLOW_DB.ANALYTICS;

-- Historical/manual reference table. Its SOURCE_YEAR may be null from old loads.
-- The Python bulk loader and dbt staging use SALES_INGEST_TEST instead.
CREATE TABLE IF NOT EXISTS RETAILFLOW_DB.RAW.SALES (
    INVOICE VARCHAR,
    STOCK_CODE VARCHAR,
    DESCRIPTION VARCHAR,
    QUANTITY INTEGER,
    INVOICE_DATE TIMESTAMP_NTZ,
    PRICE NUMBER(12,2),
    CUSTOMER_ID VARCHAR,
    COUNTRY VARCHAR,
    SOURCE_YEAR VARCHAR
);

-- Automated ingestion target. The LIKE statement is appropriate for a fresh setup.
CREATE TABLE IF NOT EXISTS RETAILFLOW_DB.RAW.SALES_INGEST_TEST
LIKE RETAILFLOW_DB.RAW.SALES;

-- Matches the table and column names used by upload_to_stage.py.
-- The current bulk loader uses INGESTION_AUDIT; the older load_sales.py
-- sample loader still uses INGESTION_LOG, so both are retained.
CREATE TABLE IF NOT EXISTS RETAILFLOW_DB.RAW.INGESTION_AUDIT (
    FILE_NAME VARCHAR,
    FILE_HASH VARCHAR,
    STATUS VARCHAR,
    ROWS_LOADED INTEGER,
    ERROR_MESSAGE VARCHAR,
    ATTEMPTED_AT TIMESTAMP_LTZ DEFAULT CURRENT_TIMESTAMP()
);

-- Legacy/sample loader support (used by load_sales.py, not upload_to_stage.py).
CREATE TABLE IF NOT EXISTS RETAILFLOW_DB.RAW.INGESTION_LOG (
    FILE_NAME VARCHAR,
    FILE_HASH VARCHAR,
    ROW_COUNT INTEGER,
    LOADED_AT TIMESTAMP_NTZ DEFAULT CURRENT_TIMESTAMP()
);

CREATE FILE FORMAT IF NOT EXISTS RETAILFLOW_DB.RAW.RETAIL_CSV_FORMAT
    TYPE = CSV
    SKIP_HEADER = 1
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    EMPTY_FIELD_AS_NULL = TRUE
    NULL_IF = ('')
    TIMESTAMP_FORMAT = 'AUTO';

CREATE STAGE IF NOT EXISTS RETAILFLOW_DB.RAW.RETAIL_STAGE
    FILE_FORMAT = RETAILFLOW_DB.RAW.RETAIL_CSV_FORMAT;

-- NEXT: configure Snowflake environment variables outside version control,
-- prepare the two CSV files, and run: python upload_to_stage.py
-- The loader handles PUT, COPY INTO, SHA-256 file hashes, and attempt logging.
-- Repeated ingestion should be checked against the audit and row counts.
-- Optional read-only checks: sql/validation/retailflow_validation.sql
