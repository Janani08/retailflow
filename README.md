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

**RetailFlow** is an end-to-end retail data engineering pipeline built to transform raw, fragmented transactional data into reliable, well-structured, analytics-ready datasets. It combines automated Python ingestion, Snowflake, dbt, and Data Vault 2.0 to manage data quality, preserve historical information, and deliver consistent data for downstream analysis and reporting. Processing over one million retail transactions, the pipeline provides six integrated analytics marts, supported by automated validation, financial reconciliation, ingestion monitoring, and GitHub Actions CI.

<table>
  <tr>
    <td align="center" width="33%">
      <h3>1.07M Records</h3>
      Python-to-Snowflake ingestion
    </td>
    <td align="center" width="33%">
      <h3>Data Vault 2.0</h3>
      3 Hubs · 2 Links · 3 Historized Satellites
    </td>
    <td align="center">
      <h3>6 Analytics Marts</h3>
      Vault-integrated reporting
    </td>
  </tr>
  <tr>
    <td align="center" width="33%">
      <h3>End-to-End ELT</h3>
      Python · Snowflake · dbt · analytics delivery
    </td>
    <td align="center">
      <h3>Automated CI</h3>
      GitHub Actions · Snowflake-backed dbt testing
    </td>
    <td align="center">
      <h3>Data Reliability</h3>
      Historical integrity · reconciliation · ingestion auditing
    </td>
  </tr>
</table>

**Engineering Highlights:** Traceable historical modeling · source-aware data quality decisions · reconciled financial measures · auditable ingestion and automated validation

---

## Project Overview

RetailFlow ingests, organizes, validates, and transforms raw retail transactions into curated datasets for business analytics.

The project uses the UCI Online Retail II dataset, containing over 1 million transactional records from a UK-based online retailer between December 2009 and December 2011.

The implemented pipeline supports historical observations, data quality monitoring, and analytics-ready reporting. The implemented pipeline has passed automated build and reconciliation tests in Snowflake CI. Clean-account reproducibility is separately identified under Scope for Improvement.


## Architecture

```mermaid
flowchart TD
    A["UCI Online Retail II<br/>1,067,371 raw records"]
    B["Python Ingestion<br/>SHA-256 · Audit Logging"]
    C[("Snowflake RAW")]
    D["dbt Staging<br/>Standardization · Deduplication"]
    E["Data Vault 2.0<br/>3 Hubs · 2 Links · 3 Satellites"]
    F["Transaction Detail<br/>vault_sales_lines"]
    G["Shared Reporting Layer<br/>int_vault_sales"]
    H["6 Analytics Marts<br/>Sales · Products · Customers · Invoices"]
    I["GitHub Actions CI<br/>dbt Validation · Snowflake Builds & Tests"]

    A --> B --> C --> D
    D --> E
    D --> F
    E --> G
    F --> G
    G --> H
    I -.-> G

    classDef source fill:#E8F2FF,stroke:#3679C7,color:#173B65
    classDef vault fill:#F1EAFE,stroke:#8B63C7,color:#483071
    classDef reporting fill:#E5F5EF,stroke:#399978,color:#235D49
    classDef automation fill:#FFF1DC,stroke:#D49A37,color:#805A1F

    class A,B,C,D source
    class E vault
    class F,G,H reporting
    class I automation
```
The implemented reporting layer combines source-derived transaction measures with Vault Hubs, the Invoice–Product Link, and all three historized Satellites through `int_vault_sales`. All six analytics marts consume that shared model. Historical attributes and ambiguity flags are available there; the marts retain original transaction values for sales calculations. The Invoice–Customer Link exists in the Vault but is not directly joined in `int_vault_sales`.
Automated dbt validation and testing are implemented using GitHub Actions CI, with model builds executed in an isolated Snowflake CI schema.


## Engineering Implementation

Each component is documented through the problem it addresses, the challenges in its implementation, the verified findings, and the engineering decisions behind the solution.

### 1. Source Profiling and Warehouse Foundation

- **Problem solved:** Established the Snowflake foundation for processing **1,067,371 retail transactions** and profiled source characteristics before designing transformations and historical models.
- **Technical challenges:** Incomplete customer identifiers, negative quantities, and overlapping source periods meant raw transaction counts could not be treated as clean business metrics without investigation.
- **Key findings:** Raw-data profiling identified **53,628 unique invoices**, **5,300 products**, **243,007 records without customer IDs**, and **22,950 negative-quantity records**.
- **Engineering decision:** Preserve raw source observations for traceability and implement quality and deduplication rules downstream, rather than silently altering the original records. Source-period CSV preparation uses Python/pandas; the Snowflake setup is version-controlled in `sql/setup.sql`.

### 2. Automated Python-to-Snowflake Ingestion

- **Problem solved:** Automated ingestion of both source periods into Snowflake using Python, an internal stage, and `COPY INTO`, with `SOURCE_YEAR` metadata maintained in `RAW.SALES_INGEST_TEST`.
- **Technical challenges:** Repeated executions risked unnecessary file reprocessing, and load outcomes needed to be distinguishable from data-transformations applied later in dbt.
- **Key findings:** Snowflake load history confirmed **1,067,371** loaded rows. Unchanged-file reruns skipped duplicate loads and preserved the original RAW row count.
- **Engineering decision:** Use Snowflake's native load-history safeguards alongside file tracking and separate application-level auditing. Source connection details are supplied through environment variables rather than hard-coded credentials. Interrupted, partial, changed-file, and concurrent load behavior remains subject to targeted fault testing.
<p align="center">
  <img src="docs/screenshots/02_ingestion.png" alt="Snowflake raw transaction counts by source period" width="690">
</p>
<p align="center"><em>Snowflake RAW ingestion: 525,461 and 541,910 records loaded across the two source periods, totaling 1,067,371.</em></p>


### 3. dbt Staging and Incremental Data Vault 2.0

- **Problem solved:** Built a dbt transformation layer and incremental Data Vault 2.0 model comprising **three Hubs** (Customer, Product, Invoice), **two Links** (Invoice–Product, Invoice–Customer), and **three historized Satellites** (Customer, Product, Invoice).
- **Technical challenges:** Historical modeling needed stable hash-based business keys, change detection, source-aware duplicate handling, and safe treatment of distinct product observations recorded at identical timestamps.
- **Key findings:** Staging removed **22,523 verified cross-file duplicate records**, yielding **1,044,848** curated transaction lines. Verified Link-to-Hub referential integrity, Satellite version-key uniqueness, and unchanged-input incremental stability. A separate historical completeness check identified and recovered **13** previously omitted simultaneous product observations, leaving **zero missing observations within conflicting groups**.
- **Engineering decision:** Deduplicate only verified cross-file overlap; preserve repeated within-source lines where there is no unique line identifier. Retain every distinct same-timestamp Satellite observation rather than imposing a fictitious chronological order. The original **77,639** validated Satellite version count was a pre-correction baseline, not a claim about the current count.
<p align="center">
  <img src="docs/screenshots/03_data_vault.png" alt="Snowflake CI schema showing deployed Data Vault models and marts" width="520">
</p>
<p align="center"><em>Snowflake CI schema: three Hubs, two Links, three Satellites, six marts, transaction-detail table, and reporting views.</em></p>

### 4. Analytics Marts and Data Quality

- **Problem solved:** Delivered **six analyst-ready marts**—daily sales, monthly sales, product sales, customer sales, country sales, and invoice summaries—to support consistent reporting at different levels of detail.
- **Technical challenges:** Aggregations needed to handle cancellations, negative quantities, missing customer identifiers, and legitimate repeated transaction lines without diverging from the curated source totals.
- **Key findings:** Reconciled **1,044,848 transaction lines**, **£18,909,762.10 net sales**, and **£20,533,741.90 gross sales**. The original 15-model dbt baseline passed 18 automated quality tests; the subsequently expanded project also passed GitHub Actions build and testing.
- **Engineering decision:** Derive financial measures consistently from original curated transaction values and test cross-layer reconciliation, rather than treating a successful model build as evidence of correct business metrics.

<p align="center">
  <img src="docs/screenshots/04_analytics_marts.png" alt="Monthly sales mart output for the top three grossing months" width="820">
</p>
<p align="center"><em>Monthly sales mart: aggregated transaction volumes, invoice counts, gross sales, cancellation amounts, and net sales.</em></p>

### 5. Ingestion Auditability and Failure Reporting

- **Problem solved:** Implemented ingestion visibility through **SHA-256 file hashes**, load timestamps, row counts, error reporting, and `LOADED` / `SKIPPED` / `FAILED` audit statuses.
- **Technical challenges:** Application audit outcomes and Snowflake's native file-load history are distinct evidence sources; an initial successful load can predate the introduction of the custom audit log.
- **Key findings:** Verified duplicate-file skip events, failed-attempt logging, and reconciliation of Snowflake COPY history with both original file loads. Reruns did not increase the **1,067,371-row** RAW baseline.
- **Engineering decision:** Keep file-level ingestion monitoring separate from transaction-level source overlap removal. The existing code should be fault-tested for interrupted and partial loads, changed inputs, and concurrent attempts before adding more recovery logic.
<p align="center">
  <img src="docs/screenshots/05_ingestion_audit.png" alt="Ingestion audit entries with skipped and failed statuses" width="660">
</p>
<p align="center"><em>Ingestion audit trail showing duplicate-file skips and a recorded failure; these records demonstrate monitoring, not automatic recovery.</em></p>

### 6. GitHub Actions Continuous Integration

- **Problem solved:** Automated dbt project validation and Snowflake-backed model builds/tests through GitHub Actions, replacing manual-only checks when transformation code changes.
- **Technical challenges:** CI needed unattended, credential-safe Snowflake access without altering development schemas; untrusted pull requests could not be given warehouse secrets.
- **Key findings:** Both configured jobs passed: offline dbt validation and Snowflake-backed model build/testing. Historical Satellite changes and downstream reconciliation subsequently passed in the isolated CI environment.
- **Engineering decision:** Use a dedicated Snowflake service user and CI role, RSA key-pair authentication via GitHub secrets, and the isolated `RETAILFLOW_DB.RETAILFLOW_CI` schema. CI builds against previously ingested RAW data; it does not itself execute or fault-test Python ingestion.
<p align="center">
  <img src="docs/screenshots/06_github_actions_ci.png" alt="Successful GitHub Actions CI workflow with both dbt jobs passing" width="550">
</p>
<p align="center"><em>GitHub Actions CI: offline dbt validation and isolated Snowflake-backed model builds/tests both passed.</em></p>

### 7. Data Vault-to-Analytics Integration

- **Problem solved:** Connected the Data Vault to the analytics layer through `vault_sales_lines` and `int_vault_sales`, combining source-derived transaction measures with Vault keys, the Invoice–Product Link, and effective-date lookups against all **three Satellites**; **all six marts** consume the shared model.
- **Technical challenges:** Historical attributes can have multiple versions per entity, and joining them naively can multiply transaction records and revenue. Identical source transaction lines also need their original occurrence counts preserved.
- **Key findings:** The integrated model reconciles to **1,044,848 lines**, **£18,909,762.10 net sales**, and **£20,533,741.90 gross sales**. After Product Satellite correction, **872 lines** correctly carry product-history ambiguity flags; customer and invoice history ambiguity counts were zero in the CI dataset.
- **Engineering decision:** Preserve transaction-line multiplicity using occurrence counts; join Satellite history by effective period; flag conflicting descriptions without choosing an unsupported winner; keep original transaction attributes authoritative for reporting. The Invoice–Customer Link exists in the Vault but is not directly traversed by `int_vault_sales`.

| Reporting check | Reconciled value |
|---|---:|
| Transaction lines | **1,044,848** |
| Net sales | **£18,909,762.10** |
| Gross sales | **£20,533,741.90** |
| Product-history ambiguous transaction lines | **872** |

<p align="center">
  <img src="docs/screenshots/07_reconciliation.png" alt="Staging versus Vault reporting transaction and net sales reconciliation" width="700">
</p>
<p align="center"><em>Cleaned staging and Vault-integrated reporting reconcile to 1,044,848 lines and £18,909,762.10 net sales.</em></p>

### Historical Satellite Edge Case and Reporting Policy

Historical observations are ordered using recorded transaction timestamps. If multiple distinct descriptions occur for the same product at the same timestamp, the hash-based ordering is deterministic but **does not establish which description was historically first**.

The Product Satellite originally used `LAG(hashdiff)` to retain attribute changes. This could discard a simultaneous observation when it matched the preceding hash, even though a different observation existed at that same timestamp. A targeted fix retains all distinct observations for conflicting product-timestamp combinations while preserving ordinary change detection elsewhere.

| Verification in isolated Snowflake CI schema | Result |
|---|---:|
| Conflicting product-timestamp combinations before correction | 18 |
| Additional distinct conflicting observations recovered | **13** |
| Conflicting product-timestamp combinations after correction | **31** |
| Source observations still missing from conflicting groups | **0** |
| Transaction lines flagged for ambiguous product history | **872** |
| Ambiguous customer / invoice history lines | **0 / 0** |
<p align="center">
  <img src="docs/screenshots/08_historical_integrity.png" alt="Historical ambiguity flag counts from the reporting view" width="650">
</p>
<p align="center"><em>Historical reporting flags 872 transaction lines with ambiguous product history; customer and invoice ambiguity counts are zero.</em></p>

 **Engineering decision**
> Preserve every distinct source observation, do not invent chronology for same-timestamp conflicts, and flag ambiguity in the reporting layer. When a historical period is ambiguous, its historical attribute is left `NULL`; the original product description recorded on each transaction is preserved for reporting. No transaction is removed or double-counted because of a historical conflict.

**Scope of validation:** This was checked against the existing CI dataset and ordinary historical lookup behavior. Controlled late-arriving records and A → B → A reversion scenarios have **not** yet been tested. Source timestamps represent recorded observations, not independently verified moments of real-world attribute change.

### Initial Data Quality Findings

| Metric | Value |
|---|---:|
| Total records | 1,067,371 |
| Unique invoices | 53,628 |
| Unique products | 5,300 |
| Missing customer IDs | 243,007 |
| Negative quantity records | 22,950 |

These are source-level profiling results, reported separately from the cleaned staging metrics.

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

> **Engineering decision**
> Deduplication is limited to the validated cross-file overlap. Identical records within a retained source are preserved unless additional source-system evidence establishes that they are erroneous.

### Vault Integration Reconciliation

The integrated reporting model was validated against the existing staging baseline:

| Metric | Verified value |
|---|---:|
| Cleaned transaction lines | 1,044,848 |
| Net sales | £18,909,762.10 |
| Gross sales | £20,533,741.90 |

An automated dbt reconciliation test compares these measures between staging and the Vault-integrated reporting model. The test passed in GitHub Actions CI.

## Project Status

**Complete — RetailFlow data engineering solution.**

RetailFlow delivers automated Snowflake ingestion, source-aware deduplication, incremental Data Vault 2.0 modeling, historical Satellite integration, six reconciled analytics marts, ingestion auditing, automated dbt testing, and GitHub Actions CI. The implemented pipeline and reporting measures have been validated against the existing Snowflake CI dataset.

### Delivered Capabilities

- [x] Python ingestion and Snowflake RAW data loading for over one million source records
- [x] Data profiling, standardized dbt staging, and verified cross-file deduplication
- [x] Three Data Vault Hubs, two Links, and three incremental historized Satellites
- [x] Same-timestamp observation preservation and explicit historical ambiguity handling
- [x] Shared `int_vault_sales` model integrating Vault relationships and historical lookups
- [x] Six analytics marts with reconciled transaction, net-sales, and gross-sales measures
- [x] Ingestion file hashing, audit records, duplicate-file skipping, and failure reporting
- [x] Snowflake-backed dbt builds and automated data quality checks through GitHub Actions

### Scope for Improvement

The project is complete for its defined data engineering scope. The following work would strengthen operational assurance or extend how the existing data is consumed:

- **Historical incremental validation:** Controlled late-arriving records and A → B → A attribute-reversion tests. Same-timestamp Product Satellite conflicts have already been investigated and verified in CI.
- **Ingestion resilience verification:** Review and fault-test existing handling of interrupted/partial loads, changed files, and concurrent execution; add recovery code only if tests identify a gap.
- **Clean-environment reproducibility:** Independently verify the full setup and end-to-end execution in a fresh Snowflake account.
- **Duplicate monitoring:** Add optional non-destructive reporting of repeated within-source transaction records.
- **Power BI reporting:** Add an optional dashboard consuming the existing curated marts.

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

The initial warehouse load was performed manually. The automated bulk loader is `upload_to_stage.py`. After configuring Snowflake and the required environment variables, run `python upload_to_stage.py` to load both CSV files into the ingestion test table. GitHub Actions validates dbt against the existing RAW data; it does not rerun Python ingestion.

## Dataset

**Source:** [UCI Machine Learning Repository — Online Retail II](https://archive.ics.uci.edu/dataset/502/online+retail+ii)

The dataset contains transactional records from a UK-based online retailer.

Dataset credit belongs to the original creators and UCI Machine Learning Repository. Refer to the source page for dataset licensing and attribution requirements.

