# Operations Runbook

Use this runbook after the dbt project objects are deployed. It follows the Snowflake-native dbt project operations pattern from the local skill pack.

## Preflight

Set the environment you want to inspect:

```sql
SET monitor_database = 'SNOWDBT_PROD';
SET dbt_project_schema = 'DBT_PROJECTS';
SET dbt_project_name = 'SNOWDBT';
```

Always filter execution history by both project name and schema name. Project names can repeat across schemas.

## Project Inventory

```sql
SHOW DBT PROJECTS LIKE $dbt_project_name IN SCHEMA IDENTIFIER($monitor_database || '.' || $dbt_project_schema);
DESCRIBE DBT PROJECT IDENTIFIER($monitor_database || '.' || $dbt_project_schema || '.' || $dbt_project_name);
SHOW VERSIONS IN DBT PROJECT IDENTIFIER($monitor_database || '.' || $dbt_project_schema || '.' || $dbt_project_name);
```

## Execution History

Use the database-qualified table function:

```sql
SELECT QUERY_ID, QUERY_START_TIME, QUERY_END_TIME, STATE, ERROR_CODE, ERROR_MESSAGE, COMMAND, ARGS, DBT_VERSION
FROM TABLE(SNOWDBT_PROD.INFORMATION_SCHEMA.DBT_PROJECT_EXECUTION_HISTORY(
  OBJECT_NAME => 'SNOWDBT',
  OBJECT_TYPE => 'DBT PROJECT',
  DATABASE => 'SNOWDBT_PROD',
  SCHEMA => 'DBT_PROJECTS',
  RESULT_LIMIT => 20
))
WHERE SCHEMA_NAME = 'DBT_PROJECTS'
ORDER BY QUERY_START_TIME DESC
LIMIT 20;
```

`STATE = 'HANDLED_ERROR'` usually means dbt caught a compile, model, or test failure. `STATE = 'UNHANDLED_ERROR'` usually means execution failed before dbt could write complete logs.

## Logs And Artifacts

```sql
SET query_id = '<query_id_from_execution_history>';

SELECT SYSTEM$GET_DBT_LOG($query_id);
SELECT SYSTEM$LOCATE_DBT_ARTIFACTS($query_id);
SELECT SYSTEM$LOCATE_DBT_ARCHIVE($query_id);
```

Log output is limited to the last 1,000 lines. Full artifacts are available from the archive path for 14 days.

Bootstrap pre-creates `DBT_ARTIFACT_STAGE` in each environment's `OPERATIONS` schema. `SNOWDBT_ADMIN` can read/write retained artifacts; `SNOWDBT_MONITOR` is read-only. To copy the archive into durable retention:

```sql
USE ROLE SNOWDBT_ADMIN;

COPY FILES INTO @SNOWDBT_PROD.OPERATIONS.DBT_ARTIFACT_STAGE/dbt_artifacts/<query_id>
FROM '<snow://dbt/.../dbt_artifacts.zip>';
```

## Task Health

The production task is created suspended by default. Check state before enabling it:

```sql
SHOW TASKS LIKE 'RUN_SNOWDBT_DBT_PROJECT' IN SCHEMA SNOWDBT_PROD.DBT_PROJECTS;
```

Check recent task executions:

```sql
SELECT NAME, STATE, SCHEDULED_TIME, COMPLETED_TIME, ERROR_CODE, ERROR_MESSAGE, QUERY_ID
FROM TABLE(SNOWDBT_PROD.INFORMATION_SCHEMA.TASK_HISTORY(
  SCHEDULED_TIME_RANGE_START => DATEADD('day', -7, CURRENT_TIMESTAMP()),
  TASK_NAME => 'SNOWDBT_PROD.DBT_PROJECTS.RUN_SNOWDBT_DBT_PROJECT'
))
ORDER BY SCHEDULED_TIME DESC
LIMIT 20;
```

Only resume after deployment, execution history, and schedule have been reviewed:

```sql
ALTER TASK SNOWDBT_PROD.DBT_PROJECTS.RUN_SNOWDBT_DBT_PROJECT RESUME;
```

## Docs Generation

Generate dbt docs/catalog artifacts with SQL, not `snow dbt execute`:

```sql
EXECUTE DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT
  DBT_VERSION = '1.10.15'
  ARGS = 'docs generate';
```

Do not pass JSON array arguments such as `ARGS='["docs", "generate"]'`.

## Full Refresh Rule

After changing incremental model logic, unique keys, or merge strategy, run a full refresh. A normal incremental build only processes new or changed rows and will not repair data produced by old logic.

```sql
EXECUTE DBT PROJECT SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT
  DBT_VERSION = '1.10.15'
  ARGS = $$build --target dev --full-refresh --vars '{"dev_schema_suffix":"MIGUEL"}'$$;
```

## Rollback

1. Suspend scheduled prod execution.
2. Identify the last good Git SHA and project version from `SHOW VERSIONS IN DBT PROJECT`.
3. Redeploy the last good SHA or add a version from the known-good source.
4. Run `compile` or bounded `build` in prod.
5. Use Time Travel or a database/schema clone if data objects need rollback.
6. Resume the task only after validation passes.

```sql
ALTER TASK SNOWDBT_PROD.DBT_PROJECTS.RUN_SNOWDBT_DBT_PROJECT SUSPEND;

SHOW VERSIONS IN DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT;

EXECUTE DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT
  DBT_VERSION = '1.10.15'
  ARGS = 'compile --target prod';

SHOW VERSIONS IN DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT;
```

For a GitHub Actions or local rollback to a known-good SHA, check out that SHA and redeploy through the same Snowflake CLI upload path used by CI:

```bash
git checkout <last_good_sha>
snow dbt deploy -c <connection> --role SNOWDBT_PROD_DEPLOYER --warehouse SNOWDBT_PROD_WH --database SNOWDBT_PROD --schema DBT_PROJECTS --dbt-version 1.10.15 SNOWDBT --source . --profiles-dir . --default-target prod --force
snow sql -c <connection> --role SNOWDBT_PROD_RUNNER -q "EXECUTE DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT DBT_VERSION = '1.10.15' ARGS = 'compile --target prod';"
```

For data rollback, prefer a customer-approved Time Travel restore or clone workflow for `SNAPSHOT` and `ANALYTICS` instead of ad hoc deletes.
