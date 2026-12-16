# Retail Analytics Lakehouse — dbt on Databricks

A dbt project on **Databricks (Unity Catalog)** that turns raw retail data (sales, returns, customers, products, stores and dates) into tested, business-ready gold models through a **medallion architecture** (bronze → silver → gold). It also includes **SCD Type 2** customer history, reusable Jinja macros, custom tests, and **CI/CD with GitHub Actions** that builds and tests every pull request before deploying to production.

## Architecture

```
Raw retail tables (Unity Catalog schema: source)
  fact_sales · fact_returns · dim_customer · dim_product · dim_store · dim_date
        │
        ▼
BRONZE  (views, schema: bronze)      1:1 copies of the sources + key tests
        │
        ▼
SILVER  (table, schema: silver)      silver_sales_info: one row per sale,
        │                            enriched with product category and customer attributes
        ▼
GOLD    (schema: gold)               Star schema:
                                       fct_sales   (incremental MERGE, liquid clustered)
                                       fct_returns
                                       dim_customer (current rows of the SCD2 snapshot)
                                       dim_product · dim_store · dim_date
                                     Marts:
                                       mart_return_rate_by_store_category
                                       gold_gender_by_product_category

SNAPSHOT (schema: snapshots)         customer_snapshot: SCD Type 2 history of dim_customer
```

**Environments:** each target writes to its own Unity Catalog catalog, and sources resolve with `{{ target.catalog }}`, so the same code runs unchanged in every environment.

| Target | Catalog | Used by |
|---|---|---|
| `dev` | `dbt_dev` | local development |
| `ci` | `dbt_ci` | pull-request checks |
| `prod` | `dbt_prod` | deployment on merge to `main` |

A custom `generate_schema_name` macro writes models to clean schema names (`bronze`, `silver`, `gold`) instead of dbt's default `<target_schema>_<custom_schema>` prefix.

## Models

| Layer | Model | Materialization | What it does |
|---|---|---|---|
| Bronze | `bronze_sales`, `bronze_returns`, `bronze_customer`, `bronze_product`, `bronze_store`, `bronze_date` | view | Raw copies of the source tables |
| Silver | `silver_sales_info` | table | Joins sales to products and customers (LEFT JOINs, so no sales are dropped); rounds amounts and recalculates gross amount (quantity × unit price) for reconciliation |
| Gold | `fct_sales` | **incremental (Delta MERGE)** | One row per sale; reads only new and recent dates and MERGEs on `sales_id`, so late corrections update in place without duplicates; liquid clustered on `date_sk`, `store_sk` |
| Gold | `fct_returns` | table | One row per returned product line, linked to the original sale and customer |
| Gold | `dim_customer` | table | Current customer attributes from the SCD Type 2 snapshot |
| Gold | `dim_product`, `dim_store`, `dim_date` | table | Conformed dimensions |
| Gold | `mart_return_rate_by_store_category` | table | Units sold, units returned, return rate and refund amount by store and category |
| Gold | `gold_gender_by_product_category` | table | Spend, orders and average order value by gender and category |

## Data quality tests

- **Generic tests:** `unique` and `not_null` on primary and surrogate keys (`sales_id`, `customer_sk`, `store_sk`)
- **Accepted values:** gender, loyalty tier, payment method, and store names (configured as a **warning** so new stores don't block a build)
- **Custom generic test:** `generic_non_negative`, reused on monetary columns (`net_amount`, `gross_amount`)
- **Relationship tests:** every `fct_sales` key resolves to its dimension, and every return links to a real sale
- **Singular tests:**
  - `assert_gender_category_unique`: enforces the gold model's grain (one row per gender × category)
  - `assert_return_rate_between_0_and_1`: catches returns mismatched to sales
  - `non_negative_tests`: flags negative sale amounts in bronze

## SCD Type 2 snapshot

`customer_snapshot` tracks changes to `loyalty_tier`, `email` and `phone` in `dim_customer` using the **check** strategy, keyed on `customer_sk`. Deleted customers are invalidated (`hard_deletes: invalidate`), so history is preserved.

## Governance and performance (Databricks)

- **Unity Catalog grants:** gold models grant `SELECT` to the groups passed in `gold_readers`, e.g. `dbt build --vars '{gold_readers: [analysts]}'`
- **Liquid clustering** on `fct_sales` (`date_sk`, `store_sk`) for fast date- and store-filtered queries without manual partition tuning

## Macros

| Macro | Purpose |
|---|---|
| `generate_schema_name` | Clean schema names across environments |
| `rnd_amt(col, precision=2)` | Consistent rounding of monetary values |
| `multiply(col1, col2, precision=2)` | Rounded product of two columns (e.g. quantity × unit price) |

The `analyses/` folder holds exploratory SQL and Jinja examples, including an incremental-model pattern.

## CI/CD (GitHub Actions)

| Workflow | Trigger | What it runs |
|---|---|---|
| `dbt CI` (`dbt_ci.yml`) | Pull request to `main` (currently manual, see note) | `dbt build --target ci`: builds and tests everything in the isolated `dbt_ci` catalog |
| `dbt CD` (`dbt_cd.yml`) | Push / merge to `main` (currently manual, see note) | `dbt build --target prod`: deploys to `dbt_prod` |

Databricks credentials are stored as GitHub Actions secrets (`DATABRICKS_HOST`, `DATABRICKS_HTTP_PATH`, `DATABRICKS_TOKEN`) and read through `env_var()` in `ci/profiles.yml`. No credentials are committed.

> **Note:** the original Databricks trial workspace has ended, so both workflows are set to manual (`workflow_dispatch`) for now. The star-schema models were added afterwards and validated with `dbt parse`; point the `dev`/`ci`/`prod` targets at any Databricks workspace (e.g. Free Edition) and restore the triggers to run them end to end.

## Run it locally

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt

cd retail_analytics
# Add a `dev` target to ~/.dbt/profiles.yml (type: databricks, catalog: dbt_dev)
dbt deps
dbt seed
dbt build          # runs models, tests and snapshots in DAG order
```

## Tech stack

dbt Core 1.12 · dbt-databricks 1.13 · Databricks SQL Warehouse · Unity Catalog · Delta Lake · Jinja · GitHub Actions · Python 3.12

## Repository layout

```
.github/workflows/      dbt_ci.yml, dbt_cd.yml
retail_analytics/
  models/source/        source definitions
  models/bronze/        bronze views + tests
  models/silver/        silver_sales_info + tests
  models/gold/          gold aggregate
  snapshots/            SCD Type 2 customer snapshot
  macros/               schema naming, rounding, multiply
  tests/                singular and custom generic tests
  seeds/                small lookup seed
  analyses/             exploratory and Jinja examples
  ci/profiles.yml       CI/prod profile (credentials from env vars)
```
