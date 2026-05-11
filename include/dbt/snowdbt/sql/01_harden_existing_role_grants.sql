SET bootstrap_role = 'CUSTOMER_PROVISIONER_ROLE';
SET admin_role = 'SNOWDBT_ADMIN';
SET legacy_runner_role = 'SNOWDBT_RUNNER';
SET dev_ci_role = 'SNOWDBT_CI';
SET test_deployer_role = 'SNOWDBT_TEST_DEPLOYER';
SET test_runner_role = 'SNOWDBT_TEST_RUNNER';
SET prod_deployer_role = 'SNOWDBT_PROD_DEPLOYER';
SET prod_runner_role = 'SNOWDBT_PROD_RUNNER';
SET analyst_role = 'SNOWDBT_ANALYST';
SET monitor_role = 'SNOWDBT_MONITOR';
SET dev_database = 'SNOWDBT_DEV';
SET test_database = 'SNOWDBT_TEST';
SET prod_database = 'SNOWDBT_PROD';
SET test_raw_schema_fqn = 'SNOWDBT_TEST.RAW';
SET test_snapshot_schema_fqn = 'SNOWDBT_TEST.SNAPSHOT';
SET test_analytics_schema_fqn = 'SNOWDBT_TEST.ANALYTICS';
SET test_dbt_projects_schema_fqn = 'SNOWDBT_TEST.DBT_PROJECTS';
SET test_operations_schema_fqn = 'SNOWDBT_TEST.OPERATIONS';
SET test_artifact_stage_fqn = 'SNOWDBT_TEST.OPERATIONS.DBT_ARTIFACT_STAGE';
SET prod_raw_schema_fqn = 'SNOWDBT_PROD.RAW';
SET prod_snapshot_schema_fqn = 'SNOWDBT_PROD.SNAPSHOT';
SET prod_analytics_schema_fqn = 'SNOWDBT_PROD.ANALYTICS';
SET prod_dbt_projects_schema_fqn = 'SNOWDBT_PROD.DBT_PROJECTS';
SET prod_operations_schema_fqn = 'SNOWDBT_PROD.OPERATIONS';
SET prod_artifact_stage_fqn = 'SNOWDBT_PROD.OPERATIONS.DBT_ARTIFACT_STAGE';
SET dev_integrations_schema_fqn = 'SNOWDBT_DEV.INTEGRATIONS';
SET dev_operations_schema_fqn = 'SNOWDBT_DEV.OPERATIONS';
SET dev_artifact_stage_fqn = 'SNOWDBT_DEV.OPERATIONS.DBT_ARTIFACT_STAGE';
SET dev_analytics_schema_fqn = 'SNOWDBT_DEV.ANALYTICS';
SET dev_dbt_projects_schema_fqn = 'SNOWDBT_DEV.DBT_PROJECTS';
SET dev_warehouse = 'SNOWDBT_DEV_WH';
SET test_warehouse = 'SNOWDBT_TEST_WH';
SET prod_warehouse = 'SNOWDBT_PROD_WH';
SET test_project_fqn = 'SNOWDBT_TEST.DBT_PROJECTS.SNOWDBT';
SET prod_project_fqn = 'SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT';
SET prod_task_fqn = 'SNOWDBT_PROD.DBT_PROJECTS.RUN_SNOWDBT_DBT_PROJECT';
SET old_test_task_fqn = 'SNOWDBT_PROD.DBT_PROJECTS.TEST_SNOWDBT_DBT_PROJECT';
SET legacy_task_owner_role = 'SNOWDBT_CI';
SET transfer_existing_object_ownership = FALSE;
SET transfer_legacy_task_ownership = FALSE;
SET ownership_transfer_message_sql = 'SELECT ''Existing ownership transfer skipped. Set transfer_existing_object_ownership = TRUE after confirming the DBT PROJECT/TASK objects exist and no runs are active.'' AS ownership_transfer_status';
SET task_transfer_message_sql = 'SELECT ''Legacy task ownership transfer skipped. Set transfer_legacy_task_ownership = TRUE and legacy_task_owner_role to the current task owner role if old scheduled tasks exist.'' AS task_transfer_status';
SET use_legacy_task_owner_sql = IFF($transfer_legacy_task_ownership, 'USE ROLE ' || $legacy_task_owner_role, $task_transfer_message_sql);
SET suspend_prod_task_sql = IFF($transfer_legacy_task_ownership, 'ALTER TASK IF EXISTS ' || $prod_task_fqn || ' SUSPEND', $task_transfer_message_sql);
SET transfer_prod_task_ownership_sql = IFF($transfer_legacy_task_ownership, 'GRANT OWNERSHIP ON TASK ' || $prod_task_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $task_transfer_message_sql);
SET suspend_old_test_task_sql = IFF($transfer_legacy_task_ownership, 'ALTER TASK IF EXISTS ' || $old_test_task_fqn || ' SUSPEND', $task_transfer_message_sql);
SET drop_old_test_task_sql = IFF($transfer_legacy_task_ownership, 'DROP TASK IF EXISTS ' || $old_test_task_fqn, $task_transfer_message_sql);
SET transfer_test_project_ownership_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON DBT PROJECT ' || $test_project_fqn || ' TO ROLE ' || $test_deployer_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_project_ownership_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON DBT PROJECT ' || $prod_project_fqn || ' TO ROLE ' || $prod_deployer_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET grant_test_project_usage_sql = IFF($transfer_existing_object_ownership, 'GRANT USAGE, MONITOR ON DBT PROJECT ' || $test_project_fqn || ' TO ROLE ' || $test_runner_role, $ownership_transfer_message_sql);
SET grant_prod_project_usage_sql = IFF($transfer_existing_object_ownership, 'GRANT USAGE, MONITOR ON DBT PROJECT ' || $prod_project_fqn || ' TO ROLE ' || $prod_runner_role, $ownership_transfer_message_sql);
SET grant_monitor_test_project_sql = IFF($transfer_existing_object_ownership, 'GRANT MONITOR ON DBT PROJECT ' || $test_project_fqn || ' TO ROLE ' || $monitor_role, $ownership_transfer_message_sql);
SET grant_monitor_prod_project_sql = IFF($transfer_existing_object_ownership, 'GRANT MONITOR ON DBT PROJECT ' || $prod_project_fqn || ' TO ROLE ' || $monitor_role, $ownership_transfer_message_sql);
SET transfer_test_raw_tables_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL TABLES IN SCHEMA ' || $test_raw_schema_fqn || ' TO ROLE ' || $test_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_test_raw_views_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL VIEWS IN SCHEMA ' || $test_raw_schema_fqn || ' TO ROLE ' || $test_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_test_snapshot_tables_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL TABLES IN SCHEMA ' || $test_snapshot_schema_fqn || ' TO ROLE ' || $test_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_test_snapshot_views_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL VIEWS IN SCHEMA ' || $test_snapshot_schema_fqn || ' TO ROLE ' || $test_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_test_analytics_tables_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL TABLES IN SCHEMA ' || $test_analytics_schema_fqn || ' TO ROLE ' || $test_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_test_analytics_views_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL VIEWS IN SCHEMA ' || $test_analytics_schema_fqn || ' TO ROLE ' || $test_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_raw_tables_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL TABLES IN SCHEMA ' || $prod_raw_schema_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_raw_views_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL VIEWS IN SCHEMA ' || $prod_raw_schema_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_snapshot_tables_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL TABLES IN SCHEMA ' || $prod_snapshot_schema_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_snapshot_views_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL VIEWS IN SCHEMA ' || $prod_snapshot_schema_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_analytics_tables_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL TABLES IN SCHEMA ' || $prod_analytics_schema_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);
SET transfer_prod_analytics_views_sql = IFF($transfer_existing_object_ownership, 'GRANT OWNERSHIP ON ALL VIEWS IN SCHEMA ' || $prod_analytics_schema_fqn || ' TO ROLE ' || $prod_runner_role || ' COPY CURRENT GRANTS', $ownership_transfer_message_sql);

-- Run once after upgrading an existing demo account that previously used
-- SNOWDBT_CI and SNOWDBT_RUNNER across dev, test, and prod.
--
-- This script removes broad test/prod capability from the legacy roles.
-- If the existing DBT PROJECT or output objects are owned by old roles, set
-- transfer_existing_object_ownership = TRUE. If old scheduled tasks exist, set
-- transfer_legacy_task_ownership = TRUE and legacy_task_owner_role to the
-- current task owner role. The task migration runs under that owner role,
-- suspends the prod task, transfers it to SNOWDBT_PROD_RUNNER, drops the old
-- TEST_SNOWDBT_DBT_PROJECT task, and leaves the prod task suspended for review.
--
-- New installs should run 00_customer_admin_bootstrap.sql instead.
USE ROLE IDENTIFIER($bootstrap_role);

CREATE ROLE IF NOT EXISTS IDENTIFIER($test_deployer_role);
CREATE ROLE IF NOT EXISTS IDENTIFIER($test_runner_role);
CREATE ROLE IF NOT EXISTS IDENTIFIER($prod_deployer_role);
CREATE ROLE IF NOT EXISTS IDENTIFIER($prod_runner_role);
CREATE ROLE IF NOT EXISTS IDENTIFIER($analyst_role);
CREATE ROLE IF NOT EXISTS IDENTIFIER($monitor_role);

GRANT ROLE IDENTIFIER($test_deployer_role) TO ROLE IDENTIFIER($admin_role);
GRANT ROLE IDENTIFIER($test_runner_role) TO ROLE IDENTIFIER($admin_role);
GRANT ROLE IDENTIFIER($prod_deployer_role) TO ROLE IDENTIFIER($admin_role);
GRANT ROLE IDENTIFIER($prod_runner_role) TO ROLE IDENTIFIER($admin_role);
GRANT ROLE IDENTIFIER($analyst_role) TO ROLE IDENTIFIER($admin_role);
GRANT ROLE IDENTIFIER($monitor_role) TO ROLE IDENTIFIER($admin_role);

CREATE SCHEMA IF NOT EXISTS IDENTIFIER($dev_operations_schema_fqn) COMMENT = 'Development operational monitoring helpers.';
CREATE SCHEMA IF NOT EXISTS IDENTIFIER($test_operations_schema_fqn) COMMENT = 'Test operational monitoring helpers.';
CREATE SCHEMA IF NOT EXISTS IDENTIFIER($prod_operations_schema_fqn) COMMENT = 'Production operational monitoring helpers.';

CREATE STAGE IF NOT EXISTS IDENTIFIER($dev_artifact_stage_fqn)
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE')
  COMMENT = 'Durable SnowDBT development dbt artifact archive copies.';
CREATE STAGE IF NOT EXISTS IDENTIFIER($test_artifact_stage_fqn)
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE')
  COMMENT = 'Durable SnowDBT test dbt artifact archive copies.';
CREATE STAGE IF NOT EXISTS IDENTIFIER($prod_artifact_stage_fqn)
  ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE')
  COMMENT = 'Durable SnowDBT production dbt artifact archive copies.';

GRANT USAGE, MONITOR ON WAREHOUSE IDENTIFIER($dev_warehouse) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE, MONITOR ON WAREHOUSE IDENTIFIER($test_warehouse) TO ROLE IDENTIFIER($test_deployer_role);
GRANT USAGE, MONITOR, OPERATE ON WAREHOUSE IDENTIFIER($test_warehouse) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE, MONITOR ON WAREHOUSE IDENTIFIER($prod_warehouse) TO ROLE IDENTIFIER($prod_deployer_role);
GRANT USAGE, MONITOR, OPERATE ON WAREHOUSE IDENTIFIER($prod_warehouse) TO ROLE IDENTIFIER($prod_runner_role);
GRANT USAGE, MONITOR ON WAREHOUSE IDENTIFIER($test_warehouse) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE, MONITOR ON WAREHOUSE IDENTIFIER($prod_warehouse) TO ROLE IDENTIFIER($monitor_role);

GRANT USAGE ON DATABASE IDENTIFIER($dev_database) TO ROLE IDENTIFIER($test_deployer_role);
GRANT USAGE ON DATABASE IDENTIFIER($dev_database) TO ROLE IDENTIFIER($prod_deployer_role);
GRANT USAGE ON DATABASE IDENTIFIER($dev_database) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON DATABASE IDENTIFIER($test_database) TO ROLE IDENTIFIER($test_deployer_role);
GRANT USAGE ON DATABASE IDENTIFIER($test_database) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE ON DATABASE IDENTIFIER($test_database) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON DATABASE IDENTIFIER($prod_database) TO ROLE IDENTIFIER($prod_deployer_role);
GRANT USAGE ON DATABASE IDENTIFIER($prod_database) TO ROLE IDENTIFIER($prod_runner_role);
GRANT USAGE ON DATABASE IDENTIFIER($prod_database) TO ROLE IDENTIFIER($analyst_role);
GRANT USAGE ON DATABASE IDENTIFIER($prod_database) TO ROLE IDENTIFIER($monitor_role);

GRANT USAGE ON SCHEMA IDENTIFIER($dev_integrations_schema_fqn) TO ROLE IDENTIFIER($test_deployer_role);
GRANT USAGE ON SCHEMA IDENTIFIER($dev_integrations_schema_fqn) TO ROLE IDENTIFIER($prod_deployer_role);
GRANT USAGE ON SCHEMA IDENTIFIER($dev_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON SCHEMA IDENTIFIER($dev_operations_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_deployer_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_deployer_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_raw_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_snapshot_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_analytics_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON SCHEMA IDENTIFIER($test_operations_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_raw_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_snapshot_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($analyst_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT USAGE ON SCHEMA IDENTIFIER($prod_operations_schema_fqn) TO ROLE IDENTIFIER($monitor_role);

GRANT CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM
  ON SCHEMA IDENTIFIER($test_raw_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM
  ON SCHEMA IDENTIFIER($test_snapshot_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM
  ON SCHEMA IDENTIFIER($test_analytics_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM
  ON SCHEMA IDENTIFIER($prod_raw_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM
  ON SCHEMA IDENTIFIER($prod_snapshot_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM
  ON SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);

GRANT CREATE DBT PROJECT ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_deployer_role);
GRANT CREATE DBT PROJECT ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_deployer_role);
GRANT CREATE TASK ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT CREATE TASK ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT READ, WRITE ON STAGE IDENTIFIER($dev_artifact_stage_fqn) TO ROLE IDENTIFIER($admin_role);
GRANT READ, WRITE ON STAGE IDENTIFIER($test_artifact_stage_fqn) TO ROLE IDENTIFIER($admin_role);
GRANT READ, WRITE ON STAGE IDENTIFIER($prod_artifact_stage_fqn) TO ROLE IDENTIFIER($admin_role);
GRANT READ ON STAGE IDENTIFIER($dev_artifact_stage_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT READ ON STAGE IDENTIFIER($test_artifact_stage_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT READ ON STAGE IDENTIFIER($prod_artifact_stage_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT EXECUTE TASK ON ACCOUNT TO ROLE IDENTIFIER($test_runner_role);
GRANT EXECUTE TASK ON ACCOUNT TO ROLE IDENTIFIER($prod_runner_role);
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE_SAMPLE_DATA TO ROLE IDENTIFIER($test_runner_role);
GRANT IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE_SAMPLE_DATA TO ROLE IDENTIFIER($prod_runner_role);

GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES ON FUTURE TABLES IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES ON FUTURE TABLES IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT SELECT ON FUTURE TABLES IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($analyst_role);
GRANT SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($analyst_role);
GRANT SELECT ON ALL TABLES IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($analyst_role);
GRANT SELECT ON ALL VIEWS IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) TO ROLE IDENTIFIER($analyst_role);
GRANT USAGE ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT USAGE ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT MONITOR, OPERATE ON FUTURE TASKS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($test_runner_role);
GRANT MONITOR, OPERATE ON FUTURE TASKS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($prod_runner_role);
GRANT MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($dev_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON FUTURE TASKS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON FUTURE TASKS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON ALL DBT PROJECTS IN SCHEMA IDENTIFIER($dev_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON ALL DBT PROJECTS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON ALL DBT PROJECTS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON ALL TASKS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);
GRANT MONITOR ON ALL TASKS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) TO ROLE IDENTIFIER($monitor_role);

EXECUTE IMMEDIATE $use_legacy_task_owner_sql;
EXECUTE IMMEDIATE $suspend_prod_task_sql;
EXECUTE IMMEDIATE $transfer_prod_task_ownership_sql;
EXECUTE IMMEDIATE $suspend_old_test_task_sql;
EXECUTE IMMEDIATE $drop_old_test_task_sql;
USE ROLE IDENTIFIER($bootstrap_role);

EXECUTE IMMEDIATE $transfer_test_project_ownership_sql;
EXECUTE IMMEDIATE $transfer_prod_project_ownership_sql;
EXECUTE IMMEDIATE $grant_test_project_usage_sql;
EXECUTE IMMEDIATE $grant_prod_project_usage_sql;
EXECUTE IMMEDIATE $grant_monitor_test_project_sql;
EXECUTE IMMEDIATE $grant_monitor_prod_project_sql;
EXECUTE IMMEDIATE $transfer_test_raw_tables_sql;
EXECUTE IMMEDIATE $transfer_test_raw_views_sql;
EXECUTE IMMEDIATE $transfer_test_snapshot_tables_sql;
EXECUTE IMMEDIATE $transfer_test_snapshot_views_sql;
EXECUTE IMMEDIATE $transfer_test_analytics_tables_sql;
EXECUTE IMMEDIATE $transfer_test_analytics_views_sql;
EXECUTE IMMEDIATE $transfer_prod_raw_tables_sql;
EXECUTE IMMEDIATE $transfer_prod_raw_views_sql;
EXECUTE IMMEDIATE $transfer_prod_snapshot_tables_sql;
EXECUTE IMMEDIATE $transfer_prod_snapshot_views_sql;
EXECUTE IMMEDIATE $transfer_prod_analytics_tables_sql;
EXECUTE IMMEDIATE $transfer_prod_analytics_views_sql;

REVOKE USAGE, MONITOR, OPERATE ON WAREHOUSE IDENTIFIER($test_warehouse) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE, MONITOR, OPERATE ON WAREHOUSE IDENTIFIER($prod_warehouse) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON DATABASE IDENTIFIER($test_database) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON DATABASE IDENTIFIER($prod_database) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($test_raw_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($test_snapshot_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($prod_raw_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($prod_snapshot_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($prod_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE DBT PROJECT, CREATE TASK ON SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE DBT PROJECT, CREATE TASK ON SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE EXECUTE TASK ON ACCOUNT FROM ROLE IDENTIFIER($dev_ci_role);

REVOKE CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM, CREATE TASK
  ON SCHEMA IDENTIFIER($test_raw_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM, CREATE TASK
  ON SCHEMA IDENTIFIER($test_snapshot_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM, CREATE TASK
  ON SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM, CREATE TASK
  ON SCHEMA IDENTIFIER($prod_raw_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM, CREATE TASK
  ON SCHEMA IDENTIFIER($prod_snapshot_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE CREATE TABLE, CREATE VIEW, CREATE STAGE, CREATE FILE FORMAT, CREATE SEQUENCE, CREATE FUNCTION, CREATE PROCEDURE, CREATE STREAM, CREATE TASK
  ON SCHEMA IDENTIFIER($prod_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);

REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES ON FUTURE TABLES IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES ON FUTURE TABLES IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);
REVOKE SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($prod_analytics_schema_fqn) FROM ROLE IDENTIFIER($dev_ci_role);

REVOKE SELECT ON FUTURE TABLES IN SCHEMA IDENTIFIER($dev_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($dev_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON FUTURE TABLES IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON FUTURE VIEWS IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON ALL TABLES IN SCHEMA IDENTIFIER($dev_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON ALL VIEWS IN SCHEMA IDENTIFIER($dev_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON ALL TABLES IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE SELECT ON ALL VIEWS IN SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($dev_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE USAGE ON SCHEMA IDENTIFIER($test_analytics_schema_fqn) FROM ROLE IDENTIFIER($analyst_role);
REVOKE USAGE ON DATABASE IDENTIFIER($dev_database) FROM ROLE IDENTIFIER($analyst_role);
REVOKE USAGE ON DATABASE IDENTIFIER($test_database) FROM ROLE IDENTIFIER($analyst_role);

REVOKE USAGE, MONITOR, OPERATE ON WAREHOUSE IDENTIFIER($test_warehouse) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE USAGE, MONITOR, OPERATE ON WAREHOUSE IDENTIFIER($prod_warehouse) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE USAGE ON DATABASE IDENTIFIER($dev_database) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE USAGE ON DATABASE IDENTIFIER($test_database) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE USAGE ON DATABASE IDENTIFIER($prod_database) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE EXECUTE TASK ON ACCOUNT FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE IMPORTED PRIVILEGES ON DATABASE SNOWFLAKE_SAMPLE_DATA FROM ROLE IDENTIFIER($legacy_runner_role);

REVOKE USAGE ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE USAGE ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE MONITOR ON FUTURE DBT PROJECTS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE MONITOR, OPERATE ON FUTURE TASKS IN SCHEMA IDENTIFIER($test_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($legacy_runner_role);
REVOKE MONITOR, OPERATE ON FUTURE TASKS IN SCHEMA IDENTIFIER($prod_dbt_projects_schema_fqn) FROM ROLE IDENTIFIER($legacy_runner_role);
