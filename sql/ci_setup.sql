-- RetailFlow: GitHub Actions Snowflake CI bootstrap.
-- Execute with a Snowflake role permitted to create roles/users and grant access.
-- First run sql/setup.sql to create RETAILFLOW_DB and RAW objects.
-- Do NOT commit private keys, passphrases, or credentials to this repository.

USE ROLE ACCOUNTADMIN;

CREATE SCHEMA IF NOT EXISTS RETAILFLOW_DB.RETAILFLOW_CI;
CREATE ROLE IF NOT EXISTS RETAILFLOW_CI_ROLE;

-- This warehouse is the one used by the current GitHub Actions configuration.
-- Change the identifier for a different Snowflake account if needed.
GRANT USAGE ON WAREHOUSE SNOWFLAKE_LEARNING_WH
    TO ROLE RETAILFLOW_CI_ROLE;
GRANT USAGE ON DATABASE RETAILFLOW_DB
    TO ROLE RETAILFLOW_CI_ROLE;

-- Read-only access to the already-ingested source table.
GRANT USAGE ON SCHEMA RETAILFLOW_DB.RAW
    TO ROLE RETAILFLOW_CI_ROLE;
GRANT SELECT ON TABLE RETAILFLOW_DB.RAW.SALES_INGEST_TEST
    TO ROLE RETAILFLOW_CI_ROLE;

-- dbt uses this isolated schema for CI models/tests.
GRANT USAGE ON SCHEMA RETAILFLOW_DB.RETAILFLOW_CI
    TO ROLE RETAILFLOW_CI_ROLE;
GRANT CREATE TABLE, CREATE VIEW
    ON SCHEMA RETAILFLOW_DB.RETAILFLOW_CI
    TO ROLE RETAILFLOW_CI_ROLE;

CREATE USER IF NOT EXISTS RETAILFLOW_CI_USER
    TYPE = SERVICE
    DEFAULT_ROLE = RETAILFLOW_CI_ROLE
    DEFAULT_WAREHOUSE = SNOWFLAKE_LEARNING_WH
    DEFAULT_NAMESPACE = RETAILFLOW_DB.RETAILFLOW_CI
    COMMENT = 'Service user for RetailFlow GitHub Actions CI';

GRANT ROLE RETAILFLOW_CI_ROLE TO USER RETAILFLOW_CI_USER;

-- REQUIRED MANUAL STEP (not executed automatically):
-- Derive the PUBLIC key from your locally secured encrypted private key.
-- Paste ONLY the PEM body (base64, no BEGIN/END lines) into this statement
-- and execute it in Snowflake. Do not commit the filled-in value.
--
-- ALTER USER RETAILFLOW_CI_USER
--     SET RSA_PUBLIC_KEY = '<YOUR_PUBLIC_KEY_PEM_BODY>';
--
-- Confirm RSA_PUBLIC_KEY_FP via DESC USER RETAILFLOW_CI_USER;
-- Store the matching encrypted PRIVATE key and passphrase only as GitHub Secrets.
-- Use a separate role/account-appropriate procedure for key rotation.

-- OPTIONAL ADMIN INSPECTION (read-only):
-- SHOW ROLES LIKE 'RETAILFLOW_CI_ROLE';
-- DESC USER RETAILFLOW_CI_USER;

-- OPTIONAL: for an administrator to query CI-owned views from ACCOUNTADMIN.
-- Not required for the GitHub Actions workflow itself; broadens access.
-- GRANT ROLE RETAILFLOW_CI_ROLE TO ROLE ACCOUNTADMIN;

-- One-time JWT failure inspection commands and request IDs intentionally
-- omitted; they were troubleshooting artifacts, not installation steps.
