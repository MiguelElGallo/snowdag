# SnowDBT

Customer demo for running dbt Core projects natively inside Snowflake with Snowflake dbt Project objects, Snowflake sample TPC-H data, Snowsight-first development, and GitHub Actions automation.

## What This Shows

- A dbt project deployed as native Snowflake `DBT PROJECT` objects.
- Three dbt targets:
  - `dev` reads `SNOWFLAKE_SAMPLE_DATA.TPCH_SF1`.
  - `test` reads `SNOWFLAKE_SAMPLE_DATA.TPCH_SF10`.
  - `prod` reads `SNOWFLAKE_SAMPLE_DATA.TPCH_SF100`.
- A layered model:
  - `RAW` staging views over `CUSTOMER`, `ORDERS`, and `LINEITEM`.
  - `SNAPSHOT` dbt snapshots for customers and orders.
  - `ANALYTICS` star schema marts for reporting.
- GitHub Actions for PR validation, test deployment from `main`, and manual prod deployment.
- Customer-friendly setup SQL with variables at the top of each script.

## Repository Map

- `dbt_project.yml`, `profiles.yml`, `models/`, `snapshots/`, `macros/`: dbt project.
- `sql/00_customer_admin_bootstrap.sql`: customer admin bootstrap for roles, warehouses, databases, schemas, and grants.
- `sql/01_harden_existing_role_grants.sql`: migration hardening for demo accounts created before the deploy/runtime role split.
- `sql/05_optional_github_git_integration.sql`: optional Snowflake Git repository integration for Snowsight Workspaces.
- `sql/10_deploy_dbt_project_from_git.sql`: optional SQL-only deploy path from a Snowflake Git repository object.
- `sql/15_optional_scheduled_dbt_tasks.sql`: optional Snowflake task scheduling for deployed dbt projects.
- `sql/30_monitor_dbt_project_operations.sql`: Snowflake-native dbt project execution history, logs, artifacts, versions, and task health queries.
- `.github/workflows/snowflake-dbt.yml`: GitHub Actions automation using Snowflake CLI.
- `scripts/validate_snowflake_dbt_skill_compliance.sh`: static checks for the local dbt Projects on Snowflake skill-pack rules.
- `docs/`: research notes and branch strategy.

## Recommended Demo Flow

1. A customer admin reviews and runs `sql/00_customer_admin_bootstrap.sql`, after changing the `SET` variables.
2. Developers use Snowsight Workspaces connected to this GitHub repo and run dbt commands with the `dev` target.
3. Pull requests deploy a PR-specific dbt Project object and PR-specific schemas in the dev database.
4. Merges to `main` deploy and build the `test` target.
5. Manual GitHub Actions promotion deploys and builds the `prod` target from a tested commit SHA.
6. Optional Snowflake tasks are created suspended, reviewed, and then explicitly resumed when the schedule is approved.
7. Operators use `sql/30_monitor_dbt_project_operations.sql` and `docs/operations-runbook.md` to inspect versions, history, logs, artifacts, task state, and rollback.

## Verified In Snowflake

This repo was deployed to Snowflake with Snowflake CLI 3.16.0 and dbt 1.10.15.

- `SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT`: deployed and `dbt build --target dev` passed.
- `SNOWDBT_TEST.DBT_PROJECTS.SNOWDBT`: deployed and `dbt compile --target test` passed.
- `SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT`: deployed and `dbt compile --target prod` passed.

The dev build created:

- `SNOWDBT_DEV.RAW`: staging views.
- `SNOWDBT_DEV.SNAPSHOT`: dbt snapshots.
- `SNOWDBT_DEV.ANALYTICS`: reporting star schema.

The scale/promotion changes were validated with a temporary `SNOWDBT_VALIDATION` dbt Project object. A bounded dev build with `dev_schema_suffix=VALIDATION` passed twice, proving both first-run creation and incremental merge behavior. The mutable snapshot demo also produced historical rows for both customer and order snapshots. Temporary validation objects were dropped after testing.

## Snowflake Object Locations

The native Snowflake `DBT PROJECT` objects are created in the `DBT_PROJECTS` schema for each environment:

```text
SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT
SNOWDBT_TEST.DBT_PROJECTS.SNOWDBT
SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT
```

The dbt model outputs are created in separate schemas:

```text
SNOWDBT_<ENV>.RAW        -- staging views
SNOWDBT_<ENV>.SNAPSHOT   -- dbt snapshots
SNOWDBT_<ENV>.ANALYTICS  -- star schema marts
```

For this verified demo run, the full build was executed in `SNOWDBT_DEV`; `SNOWDBT_TEST` and `SNOWDBT_PROD` were deployed and compiled.

## Scale Strategy

The targets still use different Snowflake sample-data scale factors, but the project applies target-specific order-date windows before snapshots and facts:

```text
dev  -> TPCH_SF1   from 1992-01-01
test -> TPCH_SF10  from 1997-08-01
prod -> TPCH_SF100 from 1998-07-01
```

These defaults keep the customer demo realistic without making the first test/prod build unexpectedly expensive. Override the direct floor when needed:

```sql
EXECUTE DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT
  DBT_VERSION = '1.10.15'
  ARGS = $$build --target prod --vars '{"tpch_order_date_floor":"1998-08-01"}'$$;
```

`fct_orders` and `fct_order_items` are incremental merge models. If you narrow a target date window after data has already been built, rebuild the affected environment with a full refresh or drop the `SNAPSHOT` and `ANALYTICS` schemas first. dbt snapshots do not automatically remove older current rows just because the source query window changed.

Snapshots use explicit business columns instead of `check_cols='all'`, which avoids broad schema comparison and makes the SCD behavior easier to explain.

## GitHub Actions Promotion

The workflow pins Snowflake CLI and dbt Core:

```text
SNOWFLAKE_CLI_VERSION=3.16.0
DBT_VERSION=1.10.15
```

The GitHub service user should be granted the workflow roles it needs, not a single all-powerful deployment role:

```text
SNOWDBT_PR_CI              -- PR dbt project objects and PR schemas in dev
SNOWDBT_TEST_DEPLOYER      -- create/update test DBT PROJECT objects
SNOWDBT_TEST_RUNNER        -- execute test dbt builds
SNOWDBT_PROD_DEPLOYER      -- create/update prod DBT PROJECT objects
SNOWDBT_PROD_RUNNER        -- execute prod dbt builds and own scheduled prod tasks
SNOWDBT_ANALYST            -- read-only access to published prod analytics marts
SNOWDBT_MONITOR            -- inspect dbt project executions, artifacts, and task health
```

GitHub repository variables can override the defaults:

```text
SNOWFLAKE_PR_CI_ROLE
SNOWFLAKE_TEST_DEPLOY_ROLE
SNOWFLAKE_TEST_RUNTIME_ROLE
SNOWFLAKE_PROD_DEPLOY_ROLE
SNOWFLAKE_PROD_RUNTIME_ROLE
```

`SNOWDBT_CI` remains dev-only. It should not be used for test or prod deployment.

PR validation creates a PR-specific dbt Project object and schemas:

```text
SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT_PR_<PR_NUMBER>
SNOWDBT_DEV.RAW_PR_<PR_NUMBER>
SNOWDBT_DEV.SNAPSHOT_PR_<PR_NUMBER>
SNOWDBT_DEV.ANALYTICS_PR_<PR_NUMBER>
```

When the PR is closed, the workflow drops those PR-specific objects.

Production promotion requires a full 40-character commit SHA that already has a successful `push` workflow run on `main`:

```bash
gh workflow run snowflake-dbt.yml --ref main \
  -f release_sha=<tested-main-commit-sha> \
  -f confirm_prod=deploy-prod
```

This keeps prod deployment tied to a specific tested artifact instead of whatever `main` points to at dispatch time.

The SQL-only Snowflake Git path in `sql/10_deploy_dbt_project_from_git.sql` follows the same rule. It defaults to a required 40-character commit SHA. `DEV` can deploy from `branches/main` only when `allow_mutable_branch_ref = TRUE`; `TEST` and `PROD` reject mutable branch refs.

If an account already ran an older version of this demo, run `sql/01_harden_existing_role_grants.sql` after reviewing the variables. It grants the new test/prod deploy and runtime roles, removes broad test/prod grants from the legacy `SNOWDBT_CI` and `SNOWDBT_RUNNER` roles, and leaves GitHub Actions ready to use the new defaults. Set `transfer_existing_object_ownership = TRUE` in that script when existing test/prod dbt project, prod task, or dbt output relations are still owned by legacy roles; the script suspends the old prod task, transfers ownership, and leaves the task suspended for explicit review.

## Scheduled Tasks

`sql/15_optional_scheduled_dbt_tasks.sql` creates or updates the prod task under `SNOWDBT_PROD_RUNNER` and leaves it suspended by default:

```sql
SET resume_task_after_create = FALSE;
```

Set that variable to `TRUE`, or run the explicit resume command after review, only when recurring prod builds are approved:

```sql
ALTER TASK SNOWDBT_PROD.DBT_PROJECTS.RUN_SNOWDBT_DBT_PROJECT RESUME;
```

## Monitoring And Operations

Use `sql/30_monitor_dbt_project_operations.sql` for Snowflake-native operational checks:

- `SHOW DBT PROJECTS`, `DESCRIBE DBT PROJECT`, and `SHOW VERSIONS`.
- `DBT_PROJECT_EXECUTION_HISTORY()` with mandatory `SCHEMA_NAME` filtering.
- `SYSTEM$GET_DBT_LOG`, `SYSTEM$LOCATE_DBT_ARTIFACTS`, and `SYSTEM$LOCATE_DBT_ARCHIVE`.
- Scheduled task state and recent task history.
- SQL-only `docs generate` example.

See `docs/operations-runbook.md` for failed-run triage, artifact retention, task resume criteria, full-refresh guidance, and rollback steps.

Run the local compliance check before handoff:

```bash
./scripts/validate_snowflake_dbt_skill_compliance.sh
```

## Mutable Snapshot Demo

The standard TPC-H sample data is static, so the normal snapshots prove structure more than change capture. To show real SCD behavior, run `sql/20_optional_mutable_snapshot_demo.sql` in dev with `apply_mutations = FALSE`. It creates a small mutable TPC-H-shaped source under `SNOWDBT_DEV.DEMO_SOURCE`.

Run the first snapshot/build with the mutable source:

```sql
EXECUTE DBT PROJECT SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT
  DBT_VERSION = '1.10.15'
  ARGS = $$build --target dev --vars '{"use_mutable_tpch_source":true,"dev_schema_suffix":"MUTABLE_DEMO"}'$$;
```

Change `apply_mutations` to `TRUE`, run `sql/20_optional_mutable_snapshot_demo.sql` again, then run the same dbt command again. Historical rows should appear in:

```text
SNOWDBT_DEV.SNAPSHOT_MUTABLE_DEMO.SNAP_CUSTOMERS
SNOWDBT_DEV.SNAPSHOT_MUTABLE_DEMO.SNAP_ORDERS
```

## Personal Dev Schemas

Developers should not run shared dev builds while experimenting. Use a personal schema suffix so dbt writes to your own dev schemas:

```text
SNOWDBT_DEV.RAW_<SUFFIX>
SNOWDBT_DEV.SNAPSHOT_<SUFFIX>
SNOWDBT_DEV.ANALYTICS_<SUFFIX>
```

Use uppercase letters, numbers, and underscores only. Good suffixes are `MIGUEL`, `JANE_DOE`, or `TICKET_123`; avoid emails or values with dashes.
The dbt macro validates this and fails compilation for lowercase letters, dashes, spaces, punctuation, or values longer than 64 characters.

Create your personal schemas once:

```sql
USE ROLE SNOWDBT_DEVELOPER;
USE WAREHOUSE SNOWDBT_DEV_WH;
USE DATABASE SNOWDBT_DEV;

CREATE SCHEMA IF NOT EXISTS RAW_MIGUEL;
CREATE SCHEMA IF NOT EXISTS SNAPSHOT_MIGUEL;
CREATE SCHEMA IF NOT EXISTS ANALYTICS_MIGUEL;
```

In a Snowflake worksheet, include the dbt command inside `ARGS`. Dollar-quoted strings make the JSON easier to read:

```sql
EXECUTE DBT PROJECT SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT
  DBT_VERSION = '1.10.15'
  ARGS = $$build --target dev --vars '{"dev_schema_suffix":"MIGUEL"}'$$;
```

In the Snowsight dbt Project object UI, do not type `dbt build` into the additional arguments field. Pick the command from the UI first:

```text
Command: dbt build
Additional arguments: --target dev --vars '{"dev_schema_suffix":"MIGUEL"}'
```

If the UI already selected the `dev` target and generated `--target dev`, use only:

```text
--vars '{"dev_schema_suffix":"MIGUEL"}'
```

In a Snowsight dbt Workspace, run the equivalent dbt command:

```bash
dbt build --target dev --vars '{"dev_schema_suffix":"MIGUEL"}'
```

With no `dev_schema_suffix`, `dev` keeps the shared demo behavior and writes to `RAW`, `SNAPSHOT`, and `ANALYTICS`. `dev_schema_suffix` is intentionally rejected for `test` and `prod` so personal schema isolation cannot leak into promoted environments.

## Branch Strategy

Use `main` plus short-lived `feature/*` branches. Keep environments in dbt/Snowflake targets, not long-lived Git branches. This keeps the demo simple and aligns with Snowflake dbt Project object versioning: every deployment creates an immutable version inside Snowflake.

See `docs/branch-strategy-recommendation.md` for the full justification.
