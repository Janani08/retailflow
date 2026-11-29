# RetailFlow
### Retail Data Engineering Pipeline

An end-to-end retail data engineering project using real transactional data to explore cloud data warehousing, historical data modeling, and automated data quality testing.

**Tech Stack:** Python · SQL · Snowflake · dbt · Data Vault 2.0 · Git · GitHub Actions CI · Power BI (planned)

## Project Overview

RetailFlow demonstrates how raw retail transactions can be ingested, organized, validated, and transformed into reliable datasets for business analytics.

The project uses the UCI Online Retail II dataset, containing over 1 million transactional records from a UK-based online retailer between December 2009 and December 2011.

The goal is to develop a reproducible data pipeline that supports historical analysis, data quality monitoring, and analytics-ready reporting.

## Architecture

**Target pipeline architecture:**

```text
UCI Online Retail II dataset
         |
         v
Python Data Ingestion
         |
         v
Snowflake RAW Layer
         |
         v
dbt Transformations
         |
         v
Data Vault 2.0
(Hubs, Links, Satellites)
         |
         v
Analytics Data Marts
         |
         v
Analytics-Ready Datasets
```

The implemented reporting layer combines transaction-level data with existing Data Vault Hubs and Links through a shared intermediate model. All six analytics marts consume this model. Further historical integration through the Satellites remains an architectural enhancement.

Automated dbt validation and testing are implemented using GitHub Actions CI, with model builds executed in an isolated Snowflake CI schema.

## Current Implementation

**Phase 1 — Data exploration and initial warehouse setup**

- Configured an isolated Conda environment.
- Explored the original Excel dataset using pandas.
- Converted both Excel worksheets into CSV files.
- Created the Snowflake database and schemas.
- Loaded 1,067,371 transaction records into Snowflake.
- Executed initial SQL-based data profiling.

**Phase 2 — Automated Snowflake Bulk Ingestion**

- Established secure Python–Snowflake connectivity using environment variables.
- Implemented automated CSV uploads to a Snowflake internal stage.
- Used `COPY INTO` to load both CSV files into `RAW.SALES_INGEST_TEST`.
- Successfully loaded 1,067,371 transaction records.
- Populated `SOURCE_YEAR` for all records in the automated ingestion test table.
- Verified file-level duplicate prevention: repeated executions processed zero additional files and preserved the original row count.

**Current limitation:** File-level duplicate prevention relies on Snowflake's load history. Confirmed cross-file transaction duplication is handled separately in dbt staging. Comprehensive failure recovery remains under development.

**Phase 3 — dbt Transformations and Data Vault 2.0**

- Configured dbt with Snowflake and separate staging, Data Vault, and analytics schemas.
- Implemented staging transformations for standardized transaction data.
- Built three Hubs (Customer, Product, Invoice), two Links (Invoice–Product, Invoice–Customer), and three Satellites (Customer, Product, Invoice).
- Implemented incremental loading for Data Vault models.
- Verified satellite version-key uniqueness and Link-to-Hub referential integrity.
- Identified 18 product timestamp conflicts requiring careful historical interpretation.

**Phase 4 — Analytics Data Marts and Quality Testing**

- Built six analytics marts: daily sales, monthly sales, product sales, customer sales, country sales, and invoice summaries.
- Implemented automated dbt tests for key fields and uniqueness constraints.
- Added sales reconciliation tests across staging, daily, and monthly models.
- Successfully built all 15 original dbt models and passed 18 automated data quality tests.

**Phase 5 — Ingestion Monitoring and Recovery**

- Implemented an ingestion audit table with `LOADED`, `SKIPPED`, and `FAILED` statuses.
- Added SHA-256 file hashing, ingestion timestamps, loaded-row counts, and error reporting.
- Verified duplicate-file skipping and failure logging.
- Updated the ingestion script to locate source files independently of the current working directory.
- Verified repeated ingestion runs without adding duplicate records.

**Remaining limitations:** Complete late-arriving-data validation, concurrent ingestion handling, and comprehensive failure recovery remain unfinished.

**Phase 6 — GitHub Actions Continuous Integration**

- Implemented GitHub Actions CI to automatically validate the dbt project when relevant changes are pushed to `main`.
- Configured offline dbt parsing for pull requests and Snowflake-backed model builds and tests for pushes to `main` and manually triggered runs.
- Created a dedicated Snowflake service user and restricted CI role, using RSA key-pair authentication and GitHub repository secrets.
- Configured dbt to build models and execute tests in the isolated `RETAILFLOW_DB.RETAILFLOW_CI` schema, without modifying the existing development schemas.
- Verified successful execution of both GitHub Actions jobs: offline dbt validation and Snowflake-backed dbt build and testing.

**Phase 7 — Data Vault Integration with Analytics Marts**

- Added a transaction-detail model that stores identical transaction-line values with their occurrence counts, preserving repeated records without applying unsupported within-source deduplication.
- Implemented a shared reporting model, `int_vault_sales`, combining transaction details with existing Data Vault Hubs and the Invoice–Product Link.
- Updated all six analytics marts to consume the shared Vault-integrated reporting model.
- Added automated reconciliation of transaction counts, net sales, and gross sales against cleaned staging data.
- Verified successful execution of the integrated models and automated tests through GitHub Actions CI.

### Initial Data Quality Findings

| Metric | Value |
|---|---:|
| Total records | 1,067,371 |
| Unique invoices | 53,628 |
| Unique products | 5,300 |
| Missing customer IDs | 243,007 |
| Negative quantity records | 22,950 |

These results are preliminary and will be revisited during data validation.

**Known limitation:** The original manually loaded `RAW.SALES` table has an unpopulated `SOURCE_YEAR` column. The automated ingestion test table correctly populates source-period metadata.

### Cross-File Duplicate Investigation

Historical validation identified 1,088 invoice IDs appearing in both source files.

Comparison of transaction-line contents and occurrence counts confirmed that these overlapping invoices contained identical records across the two files.

A source-aware deduplication rule was implemented in dbt staging, retaining the first file's records for overlapping invoices while preserving repeated transaction lines within the retained source.

- Raw records preserved: **1,067,371**
- Cleaned staging records: **1,044,848**
- Cross-file duplicate records excluded: **22,523**

The downstream dbt models were rebuilt and all existing tests passed.

### Within-Source Duplicate Handling

Further investigation identified identical transaction records within individual source files. Since the dataset does not provide unique transaction-line identifiers, these records cannot be reliably classified as accidental duplicates or separate transactions.

RetailFlow therefore preserves repeated records within the retained source rather than applying unsupported deduplication rules. The Vault-integrated reporting model preserves their occurrence counts so that transaction volumes and financial measures remain consistent with cleaned staging data.

**Engineering decision:** Deduplication is limited to the validated cross-file overlap. Identical records within a retained source are preserved unless additional source-system evidence establishes that they are erroneous.

### Vault Integration Reconciliation

The integrated reporting model was validated against the existing staging baseline:

| Metric | Verified value |
|---|---:|
| Cleaned transaction lines | 1,044,848 |
| Net sales | £18,909,762.10 |
| Gross sales | £20,533,741.90 |

An automated dbt reconciliation test compares these measures between staging and the Vault-integrated reporting model. The test passed in GitHub Actions CI.

## Implementation Status

**Core data engineering pipeline implemented and validated.**

RetailFlow includes automated ingestion, incremental Data Vault 2.0 models, six analytics marts, data quality testing, ingestion monitoring, and verified GitHub Actions CI.

### Completed Implementation

- [x] Data exploration, profiling, and Snowflake warehouse setup
- [x] Automated Python ingestion of over 1 million retail records
- [x] Standardized dbt staging transformations and source-aware deduplication
- [x] Incremental Data Vault 2.0 modeling with Hubs, Links, and historized Satellites
- [x] Six analytics data marts covering sales, customers, products, invoices, and geography
- [x] Shared Vault-integrated reporting model consumed by all six marts
- [x] Automated dbt data quality tests and sales reconciliation
- [x] SHA-256 file hashing, ingestion audit logging, duplicate-file prevention, and basic failure handling
- [x] GitHub Actions CI with secure Snowflake authentication and isolated model builds
- [x] Documented within-source duplicate handling policy

### Further Enhancements

The core pipeline is implemented and has passed automated build and data quality checks. Further improvements focus on:

- **Historical validation:** Expanding tests for late-arriving records, attribute changes, and timestamp conflicts in Data Vault Satellites.
- **Historical reporting integration:** Extending the Vault-integrated reporting layer to incorporate historized Satellite attributes where required.
- **Ingestion resilience:** Strengthening recovery behavior for interrupted loads, changed files, and concurrent execution.
- **Reproducibility:** Verifying complete setup and execution from a clean environment using documented instructions.
- **Duplicate monitoring:** Adding non-destructive duplicate flagging and occurrence-count reporting for repeated records within source files.
- **Business intelligence:** Extending the analytics layer with Power BI reporting.

## Repository Structure

```text
retailflow/
├── .github/
│   ├── workflows/
│   │   └── dbt-ci.yml
│   └── dbt/
│       └── profiles.yml
├── requirements-ci.txt
├── explore_data.py
├── prepare_data.py
├── test_snowflake_connection.py
├── load_sales.py
├── upload_to_stage.py
├── sql/
│   └── setup.sql
├── retailflow_dbt/
│   ├── dbt_project.yml
│   ├── models/
│   │   ├── staging/
│   │   ├── data_vault/
│   │   │   └── vault_sales_lines.sql
│   │   └── marts/
│   │       └── int_vault_sales.sql
│   ├── macros/
│   └── tests/
│       └── assert_vault_sales_reconciliation.sql
├── .gitignore
└── README.md
```

Raw datasets are excluded from version control.

## Getting Started

### Prerequisites

- Python 3.11
- Conda
- Snowflake account

### Local Setup

```bash
conda create -n retail-flow python=3.11 -y
conda activate retail-flow
python -m pip install pandas openpyxl snowflake-connector-python
```

Download the UCI Online Retail II dataset and place the Excel workbook in the `data/` directory as `online_retail_II.xlsx`.

Explore the dataset:

```bash
python explore_data.py
```

Prepare the CSV files:

```bash
python prepare_data.py
```

The Snowflake database setup SQL is available in `sql/setup.sql`.

The initial warehouse load was performed manually. An automated bulk loader is now available in upload_to_stage.py. After configuring Snowflake and the required environment variables, run python upload_to_stage.py to load both CSV files into the ingestion test table.

## Dataset

**Source:** [UCI Machine Learning Repository — Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii)

The dataset contains transactional records from a UK-based online retailer.

Dataset credit belongs to the original creators and UCI Machine Learning Repository. Refer to the source page for dataset licensing and attribution requirements.

## Project Status

**Core pipeline operational — ongoing engineering enhancements.**

RetailFlow includes automated Snowflake ingestion, dbt staging transformations, incremental Data Vault 2.0 models, six Vault-integrated analytics marts, automated data quality tests, source-aware deduplication, ingestion audit logging, and verified GitHub Actions CI.

The pipeline provides curated datasets for downstream analytical use. Additional engineering improvements focus on historical validation, ingestion resilience, reproducibility, and reporting.