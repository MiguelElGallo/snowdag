SET monitor_role = 'SNOWDBT_MONITOR';
SET monitor_warehouse = 'SNOWDBT_PROD_WH';
SET monitor_database = 'SNOWDBT_PROD';
SET dbt_project_schema = 'DBT_PROJECTS';
SET dbt_project_name = 'SNOWDBT';
SET run_task_name = 'RUN_SNOWDBT_DBT_PROJECT';
SET history_function_fqn = 'SNOWDBT_PROD.INFORMATION_SCHEMA.DBT_PROJECT_EXECUTION_HISTORY';
SET task_history_function_fqn = 'SNOWDBT_PROD.INFORMATION_SCHEMA.TASK_HISTORY';
SET history_limit = 20;
SET lookback_days = 7;
SET artifact_stage_fqn = 'SNOWDBT_PROD.OPERATIONS.DBT_ARTIFACT_STAGE';

SET dbt_project_fqn = $monitor_database || '.' || $dbt_project_schema || '.' || $dbt_project_name;
SET show_projects_sql = 'SHOW DBT PROJECTS LIKE ''' || $dbt_project_name || ''' IN SCHEMA ' || $monitor_database || '.' || $dbt_project_schema;
SET describe_project_sql = 'DESCRIBE DBT PROJECT ' || $dbt_project_fqn;
SET show_versions_sql = 'SHOW VERSIONS IN DBT PROJECT ' || $dbt_project_fqn;
SET latest_log_sql = 'SELECT ''No dbt project executions found for ' || $dbt_project_fqn || '.'' AS dbt_log';
SET latest_artifacts_sql = 'SELECT ''No dbt project executions found for ' || $dbt_project_fqn || '.'' AS artifacts_location';
SET latest_archive_sql = 'SELECT ''No dbt project executions found for ' || $dbt_project_fqn || '.'' AS archive_location';

-- Operator runbook SQL for dbt Projects on Snowflake.
-- Set both monitor_database and the *_function_fqn variables when changing env.
-- Every execution-history query is database-qualified and pre-filters by
-- OBJECT_NAME, DATABASE, SCHEMA, OBJECT_TYPE, and RESULT_LIMIT.
USE ROLE IDENTIFIER($monitor_role);
USE WAREHOUSE IDENTIFIER($monitor_warehouse);
USE DATABASE IDENTIFIER($monitor_database);
USE SCHEMA IDENTIFIER($dbt_project_schema);

EXECUTE IMMEDIATE $show_projects_sql;
EXECUTE IMMEDIATE $describe_project_sql;
EXECUTE IMMEDIATE $show_versions_sql;

SELECT QUERY_ID, QUERY_START_TIME, QUERY_END_TIME, STATE, ERROR_CODE, ERROR_MESSAGE, COMMAND, ARGS, DBT_VERSION, DBT_SNOWFLAKE_VERSION
FROM TABLE(IDENTIFIER($history_function_fqn)(
  OBJECT_NAME => $dbt_project_name,
  OBJECT_TYPE => 'DBT PROJECT',
  DATABASE => $monitor_database,
  SCHEMA => $dbt_project_schema,
  RESULT_LIMIT => $history_limit
))
WHERE SCHEMA_NAME = UPPER($dbt_project_schema)
ORDER BY QUERY_START_TIME DESC;

SET latest_query_id = (
  SELECT QUERY_ID
  FROM TABLE(IDENTIFIER($history_function_fqn)(
    OBJECT_NAME => $dbt_project_name,
    OBJECT_TYPE => 'DBT PROJECT',
    DATABASE => $monitor_database,
    SCHEMA => $dbt_project_schema,
    RESULT_LIMIT => 1
  ))
  WHERE SCHEMA_NAME = UPPER($dbt_project_schema)
  ORDER BY QUERY_START_TIME DESC
  LIMIT 1
);

SELECT QUERY_ID, QUERY_START_TIME, QUERY_END_TIME, STATE, ERROR_CODE, ERROR_MESSAGE, COMMAND, ARGS
FROM TABLE(IDENTIFIER($history_function_fqn)(
  OBJECT_NAME => $dbt_project_name,
  OBJECT_TYPE => 'DBT PROJECT',
  DATABASE => $monitor_database,
  SCHEMA => $dbt_project_schema,
  RESULT_LIMIT => $history_limit
))
WHERE SCHEMA_NAME = UPPER($dbt_project_schema)
  AND STATE != 'SUCCESS'
ORDER BY QUERY_START_TIME DESC;

SELECT NAME, DATABASE_NAME, SCHEMA_NAME, STATE, SCHEDULED_TIME, COMPLETED_TIME, ERROR_CODE, ERROR_MESSAGE, QUERY_ID
FROM TABLE(IDENTIFIER($task_history_function_fqn)(
  SCHEDULED_TIME_RANGE_START => DATEADD('day', -$lookback_days, CURRENT_TIMESTAMP()),
  TASK_NAME => $monitor_database || '.' || $dbt_project_schema || '.' || $run_task_name,
  RESULT_LIMIT => $history_limit
))
WHERE SCHEMA_NAME = UPPER($dbt_project_schema)
ORDER BY SCHEDULED_TIME DESC;

SET latest_log_sql = IFF(
  $latest_query_id IS NULL,
  $latest_log_sql,
  'SELECT SYSTEM$GET_DBT_LOG(''' || $latest_query_id || ''') AS dbt_log'
);
SET latest_artifacts_sql = IFF(
  $latest_query_id IS NULL,
  $latest_artifacts_sql,
  'SELECT SYSTEM$LOCATE_DBT_ARTIFACTS(''' || $latest_query_id || ''') AS artifacts_location'
);
SET latest_archive_sql = IFF(
  $latest_query_id IS NULL,
  $latest_archive_sql,
  'SELECT SYSTEM$LOCATE_DBT_ARCHIVE(''' || $latest_query_id || ''') AS archive_location'
);

EXECUTE IMMEDIATE $latest_log_sql;
EXECUTE IMMEDIATE $latest_artifacts_sql;
EXECUTE IMMEDIATE $latest_archive_sql;

SELECT 'Use SNOWDBT_ADMIN and the archive_location above to COPY FILES into @' || $artifact_stage_fqn || ' when long-term artifact retention is required.' AS archive_retention_note;

-- Generate docs/catalog artifacts for the deployed project.
-- Keep this as SQL. The Snowflake CLI dbt execute command does not support this docs command.
-- EXECUTE DBT PROJECT IDENTIFIER($dbt_project_fqn)
--   DBT_VERSION = '1.10.15'
--   ARGS = 'docs generate';
