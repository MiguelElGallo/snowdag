SET task_owner_role = 'SNOWDBT_PROD_RUNNER';
SET deploy_environment = 'PROD';
SET deploy_database = 'SNOWDBT_PROD';
SET deploy_schema = 'DBT_PROJECTS';
SET deploy_warehouse = 'SNOWDBT_PROD_WH';
SET deploy_target = 'prod';
SET dbt_project_name = 'SNOWDBT';
SET dbt_project_fqn = 'SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT';
SET dbt_version = '1.10.15';
-- Keep session-variable args short. For long selectors or JSON vars, replace
-- ARGS = $build_args below with a dollar-quoted literal before running.
SET build_args = 'build --target prod';
SET run_task_name = 'RUN_SNOWDBT_DBT_PROJECT';
SET run_schedule = 'USING CRON 0 */6 * * * UTC';
SET resume_task_after_create = FALSE;
SET run_task_fqn = $deploy_database || '.' || $deploy_schema || '.' || $run_task_name;
SET validate_project_sql = 'SHOW DBT PROJECTS LIKE ''' || $dbt_project_name || ''' IN SCHEMA ' || $deploy_database || '.' || $deploy_schema;
SET assert_project_exists_sql = 'SELECT IFF(COUNT(*)=1,''OK'',TO_VARCHAR(TO_NUMBER(''Missing dbt project''))) AS dbt_project_preflight FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))';
SET show_task_sql = 'SHOW TASKS LIKE ''' || $run_task_name || ''' IN SCHEMA ' || $deploy_database || '.' || $deploy_schema;
SET resume_task_sql = IFF(
  $resume_task_after_create,
  'ALTER TASK ' || $run_task_fqn || ' RESUME',
  'SELECT ''Task ' || $run_task_fqn || ' left suspended. Set resume_task_after_create = TRUE or run ALTER TASK ' || $run_task_fqn || ' RESUME when ready.'' AS task_state'
);

-- Optional scheduled execution for dbt Projects on Snowflake.
-- Keep these tasks in the same database/schema as the dbt project object.
-- Serverless tasks cannot run dbt project executions; use a warehouse.
-- The task owner role is the prod runtime role, not the CI/deploy role.
--
-- By default this script creates or updates the task and leaves it suspended
-- so a customer does not accidentally start recurring TPCH_SF100 builds.
-- Set resume_task_after_create = TRUE only when the schedule is approved.
USE ROLE IDENTIFIER($task_owner_role);
USE WAREHOUSE IDENTIFIER($deploy_warehouse);
USE DATABASE IDENTIFIER($deploy_database);
USE SCHEMA IDENTIFIER($deploy_schema);

EXECUTE IMMEDIATE $validate_project_sql;
EXECUTE IMMEDIATE $assert_project_exists_sql;

ALTER TASK IF EXISTS IDENTIFIER($run_task_name) SUSPEND;

CREATE OR ALTER TASK IDENTIFIER($run_task_name)
  WAREHOUSE = IDENTIFIER($deploy_warehouse)
  SCHEDULE = $run_schedule
AS
  EXECUTE DBT PROJECT IDENTIFIER($dbt_project_fqn)
    DBT_VERSION = $dbt_version
    ARGS = $build_args;

GRANT MONITOR, OPERATE ON TASK IDENTIFIER($run_task_name) TO ROLE IDENTIFIER($task_owner_role);

EXECUTE IMMEDIATE $resume_task_sql;

EXECUTE IMMEDIATE $show_task_sql;
