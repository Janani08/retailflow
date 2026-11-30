# RetailFlow

<p>
  <img alt="Python" src="https://img.shields.io/badge/Python-3776AB?style=for-the-badge&logo=python&logoColor=white">
  <img alt="SQL" src="https://img.shields.io/badge/SQL-336791?style=for-the-badge&logo=postgresql&logoColor=white">
  <img alt="Snowflake" src="https://img.shields.io/badge/Snowflake-29B5E8?style=for-the-badge&logo=snowflake&logoColor=white">
  <img alt="dbt" src="https://img.shields.io/badge/dbt-FF694B?style=for-the-badge&logo=dbt&logoColor=white">
  <img alt="Data Vault 2.0" src="https://img.shields.io/badge/Data%20Vault-2.0-8A63D2?style=for-the-badge">
  <img alt="GitHub Actions" src="https://img.shields.io/badge/GitHub%20Actions-2088FF?style=for-the-badge&logo=githubactions&logoColor=white">
</p>

### Retail Data Engineering Pipeline

## RetailFlow in a Nutshell

I built **RetailFlow**, an end-to-end retail data pipeline that ingests more than one million transactions into Snowflake, cleans overlapping source data, and models business entities and their history using **dbt and Data Vault 2.0**. A shared reporting layer integrates transaction measures with Vault Hubs, Links, and historized Satellites to serve **six analytics marts**. Automated ingestion monitoring, reconciliation checks, and GitHub Actions CI support the pipeline.

<table>
<tr>
<td align="center" width="33%"><strong>1,067,371</strong><br><sub>Raw transactions ingested</sub></td>
<td align="center" width="33%"><strong>22,523</strong><br><sub>Verified cross-file duplicates excluded</sub></td>
<td align="center" width="33%"><strong>1,044,848</strong><br><sub>Curated transaction lines</sub></td>
</tr>
<tr>
<td align="center"><strong>3 Hubs · 2 Links · 3 Satellites</strong><br><sub>Incremental Data Vault 2.0</sub></td>
<td align="center"><strong>6 analytics marts</strong><br><sub>Shared Vault-integrated reporting layer</sub></td>
<td align="center"><strong>GitHub Actions CI</strong><br><sub>Automated dbt builds and tests in Snowflake</sub></td>
</tr>
</table>

**Delivered:** Python-to-Snowflake ingestion · source-aware deduplication · incremental historical modeling · reconciled sales reporting · ingestion audit logging · automated data quality checks

---

## Project Overview

RetailFlow processes the [UCI Online Retail II dataset](https://archive.ics.uci.edu/dataset/502/online+retail+ii), containing transactions from a UK-based online retailer recorded between December 2009 and December 2011.

The pipeline preserves raw records, resolves verified overlap between the two source files, and transforms the curated data into a historized Data Vault and six downstream analytics marts. It combines source transaction measures with Vault entities and historical attributes without duplicating sales lines or changing reconciled financial totals.

### Architecture

```text
UCI Online Retail II (two source files)
                 |
                 v
       Python bulk ingestion
      (hashing, load audit)
                 |
                 v
          Snowflake RAW
                 |
                 v
      dbt staging and cleansing
    (cross-file deduplication)
                 |
           +-----+------+
           |            |
           v            v
   Data Vault 2.0   Transaction-detail
   3 Hubs           vault_sales_lines
   2 Links          (occurrence counts)
   3 Satellites           |
           |              |
           +------+-------+
                  |
                  v
            int_vault_sales
      (historical lookups, ambiguity flags,
       original transaction measures preserved)
                  |
                  v
          Six analytics marts
   Daily | Monthly | Product | Customer
           Country | Invoice
                  |
                  v
       Analytics-ready Snowflake views/tables

GitHub Actions CI --> dbt parse + isolated Snowflake build/test
```

The reporting layer is deliberately **hybrid**: sales measures come from cleaned transaction records; the shared model also joins Vault Hubs, the Invoice–Product Link, and the three historized Satellites. All six marts read from `int_vault_sales`. Historical attributes and ambiguity flags are exposed through this shared model; original transaction values remain authoritative for sales aggregation. The Invoice–Customer Link is modeled in the Vault but is not directly traversed by `int_vault_sales`.

### Implementation

#### 1. Data ingestion and Snowflake setup

- Explored the source Excel data with pandas and prepared the two CSV files for loading.
- Created Snowflake database objects and loaded **1,067,371** source records.
- Implemented Python-based uploads to an internal Snowflake stage and bulk loading through `COPY INTO`.
- Populated source-period metadata in `RAW.SALES_INGEST_TEST`.
- Implemented SHA-256 file hashing and ingestion audit records containing status, timestamp, row counts, and error information.
- Verified duplicate-file skipping, failure logging, and unchanged row counts on repeated ingestion attempts.
- Reconciled Snowflake load history with the source files and ingestion audit evidence.

**Operational scope:** Routine duplicate-file detection and failure reporting are implemented. Interrupted-load recovery, changed-file handling, and concurrent runs have not been comprehensively fault-tested.

#### 2. Staging and source-aware deduplication

The source comprises two overlapping reporting periods. Analysis identified **1,088 invoice IDs** appearing in both files; line-content and occurrence-count checks established a duplicated cross-file overlap.

| Reconciliation measure | Records |
|---|---:|
| Raw records | 1,067,371 |
| Verified cross-file duplicates excluded | 22,523 |
| Curated staging records | **1,044,848** |

**Engineering decision:** Deduplicate only the verified cross-file overlap. Identical transaction lines within a retained source are preserved because the dataset lacks unique line identifiers that would justify discarding them. `vault_sales_lines` retains occurrence counts, and the shared reporting view expands these counts so financial measures remain consistent with staging.

#### 3. Incremental Data Vault 2.0

Implemented **three Hubs**, **two Links**, and **three historized Satellites** with hash-based keys and incremental loading:

| Object type | Implemented models | Purpose |
|---|---|---|
| Hubs | Customer, Product, Invoice | Stable business-entity keys |
| Links | Invoice–Product, Invoice–Customer | Relationships between business entities |
| Satellites | Customer, Product, Invoice | Descriptive observations and their recorded timestamps |

The models have been checked for version-key uniqueness, Link-to-Hub referential integrity, and unchanged-input incremental rerun stability. Historical product observations also received targeted completeness and ambiguity checks.

**Historical change-detection edge case:** Product observations can have different descriptions at the **same recorded timestamp**. Ordering by timestamp and hash alone is deterministic but cannot establish which description was truly first. The original `LAG()` filter could silently discard a distinct simultaneous observation when it matched the previous hash.

I corrected the incremental Product Satellite rule to preserve **all distinct descriptions at conflicting timestamps** while retaining ordinary change detection elsewhere. Verification in the isolated CI schema showed:

| Historical check | Verified result |
|---|---:|
| Previously missing conflicting observations recovered | **13** |
| Conflicting product-timestamp groups represented | **31** |
| Missing source observations within conflicting groups | **0** |
| Transaction lines flagged for ambiguous product history | **872** |
| Customer / invoice history ambiguity flags | **0 / 0** |

**Engineering decision:** Preserve every distinct source observation and do not invent chronology for same-timestamp conflicts. Historical lookups expose ambiguity flags and leave ambiguous historical attributes unset. The original description recorded on each transaction is preserved for sales reporting. The 872 flagged lines are not removed from sales totals.

The history timestamps reflect recorded source observations; they do not independently establish the actual moment an upstream product attribute changed. Controlled late-arrival and A → B → A reversion scenarios remain to be tested.

#### 4. Analytics marts and Data Vault integration

Built six marts:

- **Daily sales** — transaction and sales measures by day.
- **Monthly sales** — aggregated sales by month.
- **Product sales** — product-level reporting.
- **Customer sales** — customer-level reporting.
- **Country sales** — geographic reporting.
- **Invoice summaries** — invoice-level measures.

The `vault_sales_lines` transaction-detail model preserves repeated transaction-line occurrences. The shared `int_vault_sales` model combines these measures with Vault keys and historical Satellite lookups. All six marts depend on this shared model rather than querying staging independently.

Historical Satellite lookups select the applicable recorded period without multiplying transaction rows. If multiple distinct versions exist at the same effective timestamp, the output flags that historical ambiguity rather than selecting a description as fact.

#### 5. Automated validation and CI

- Implemented dbt tests for business keys, relationships, and model quality.
- Added a custom staging-to-reporting reconciliation test for transaction count, net sales, and gross sales.
- Configured GitHub Actions to validate dbt changes and run Snowflake-backed model builds/tests in an isolated `RETAILFLOW_DB.RETAILFLOW_CI` schema.
- Used a dedicated Snowflake CI service user, role, and key-pair authentication.

**Verified reporting reconciliation**

| Measure | Result |
|---|---:|
| Cleaned transaction lines | **1,044,848** |
| Net sales | **£18,909,762.10** |
| Gross sales | **£20,533,741.90** |

These totals were preserved after the Satellite-to-reporting integration and historical conflict correction. The two configured GitHub Actions jobs passed.

### Ingestion and data-quality observations

Initial raw-data profiling identified:

| Measure | Raw-data finding |
|---|---:|
| Records | 1,067,371 |
| Unique invoices | 53,628 |
| Unique products | 5,300 |
| Missing customer IDs | 243,007 |
| Negative-quantity records | 22,950 |

These are initial source-profile figures, distinct from the curated staging metrics above. The original manually loaded `RAW.SALES` table did not have populated `SOURCE_YEAR` values; the automated ingestion test table does.

### Implementation status

**Core data engineering pipeline implemented and validated.** The current repository provides source ingestion, staging transformations, source-aware deduplication, incremental Data Vault models, historical Satellite integration, six analytics marts, automated testing, and Snowflake-backed CI.

**Remaining verification and extensions:**

- **Ingestion resilience:** Fault-test interruption, partial failure, changed-file behavior, and concurrent execution; make targeted corrections only where necessary.
- **Historical incremental correctness:** Controlled tests for late-arriving records and A → B → A attribute reversions.
- **Fresh-environment reproducibility:** Verify the documented setup end to end using a clean Snowflake environment.
- **Reporting:** An optional Power BI dashboard consuming the analytics marts.
- **Duplicate monitoring:** Optional additional non-destructive reporting of within-source repeated records.

These are explicit limits on validation and optional extensions, not unimplemented parts of the core data engineering architecture.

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
│   ├── setup.sql
│   ├── ci_setup.sql
│   └── validation/
│       └── retailflow_validation.sql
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

The source datasets are excluded from version control.

## Getting Started

### Prerequisites

- Python 3.11 and Conda
- A Snowflake account with permissions to create the required database objects
- dbt with its Snowflake adapter for warehouse transformations

### Prepare the source files

```bash
conda create -n retail-flow python=3.11 -y
conda activate retail-flow
python -m pip install pandas openpyxl snowflake-connector-python
```

Download the [UCI Online Retail II workbook](https://archive.ics.uci.edu/dataset/502/online+retail+ii) and place it at `data/online_retail_II.xlsx`.

```bash
python explore_data.py
python prepare_data.py
```

### Snowflake and ingestion

Use `sql/setup.sql` to establish the warehouse objects. Configure the required Snowflake environment variables locally; do not commit credentials.

```bash
python upload_to_stage.py
```

This script loads the prepared CSV files into the Snowflake ingestion table. Validation queries are separated into `sql/validation/retailflow_validation.sql`.

### dbt and CI

The dbt project is under `retailflow_dbt/`. Run dbt with the appropriate Snowflake profile and permissions. CI configuration is in `.github/workflows/dbt-ci.yml`, with Snowflake CI account preparation in `sql/ci_setup.sql`.

The GitHub Actions build reads from the existing RAW ingestion table; **it does not re-ingest source files**. A complete clean-account rebuild has not yet been independently verified.

## Dataset and Attribution

**Source:** [UCI Machine Learning Repository — Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii)

The dataset contains transactions from a UK-based online retailer. Credit belongs to the original dataset creators and the UCI Machine Learning Repository; refer to the dataset page for licensing and attribution information.
