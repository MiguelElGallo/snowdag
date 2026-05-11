SET deploy_role = 'SNOWDBT_CI';
SET execute_role = 'SNOWDBT_CI';
SET deploy_environment = 'DEV';
SET deploy_database = 'SNOWDBT_DEV';
SET deploy_schema = 'DBT_PROJECTS';
SET deploy_warehouse = 'SNOWDBT_DEV_WH';
SET deploy_target = 'dev';
SET integrations_database = 'SNOWDBT_DEV';
SET integrations_schema = 'INTEGRATIONS';
SET git_repository = 'SNOWDBT_GIT_REPOSITORY';
SET git_repository_fqn = 'SNOWDBT_DEV.INTEGRATIONS.SNOWDBT_GIT_REPOSITORY';
SET git_ref_type = 'branches';
SET git_ref_name = 'main';
SET allow_mutable_branch_ref = TRUE;
-- If the dbt project lives below the repository root, set this with no leading
-- or trailing slash. For this demo repository it stays empty.
SET git_project_root = '';
SET repo_url = 'https://github.com/MiguelElGallo/snowdbt.git';
SET git_api_integration = 'SNOWDBT_GITHUB_API_INTEGRATION';
SET dbt_project_name = 'SNOWDBT';
SET dbt_project_fqn = 'SNOWDBT_DEV.DBT_PROJECTS.SNOWDBT';
SET dbt_version = '1.10.15';
-- Keep session-variable args short. For long selectors or JSON vars, replace
-- ARGS = $run_args / $test_args below with a dollar-quoted literal.
SET run_args = 'run --target dev';
SET test_args = 'test --target dev';
SET git_project_root_clean = $git_project_root;
SET git_project_source_with_root = '@' || $git_repository_fqn || '/' || $git_ref_type || '/' || $git_ref_name || IFF($git_project_root_clean = '', '', '/' || $git_project_root_clean);
SET show_projects_sql = 'SHOW DBT PROJECTS LIKE ''' || $dbt_project_name || ''' IN SCHEMA ' || $deploy_database || '.' || $deploy_schema;
SET describe_project_sql = 'DESCRIBE DBT PROJECT ' || $dbt_project_fqn;
SET show_versions_sql = 'SHOW VERSIONS IN DBT PROJECT ' || $dbt_project_fqn;
SET create_project_sql = 'CREATE DBT PROJECT IF NOT EXISTS ' || $dbt_project_fqn || ' FROM ' || $git_project_source_with_root || ' DBT_VERSION = ''' || $dbt_version || ''' DEFAULT_TARGET = ''' || $deploy_target || '''';
SET add_version_sql = 'ALTER DBT PROJECT ' || $dbt_project_fqn || ' ADD VERSION FROM ' || $git_project_source_with_root;
SET alter_project_sql = 'ALTER DBT PROJECT ' || $dbt_project_fqn || ' SET DBT_VERSION = ''' || $dbt_version || ''', DEFAULT_TARGET = ''' || $deploy_target || '''';

-- Day-to-day/deployment SQL. This assumes 00_customer_admin_bootstrap.sql
-- has been run and 05_optional_github_git_integration.sql has created the
-- public Git repository object. Change only the SET values above per env.
--
-- SQL-only Snowflake Git deployment currently uses branch paths for this demo.
-- This account exposes commit scopes in the Git repository stage, but DBT
-- PROJECT creation rejects @repo/commits/<sha>. Use the GitHub Actions
-- Snowflake CLI upload path for immutable commit-SHA promotion to TEST/PROD.
--
-- DEV can use mutable branches while a developer is iterating:
--   deploy_role = 'SNOWDBT_CI'
--   execute_role = 'SNOWDBT_CI'
--   git_ref_type = 'branches'
--   git_ref_name = 'main'
--   allow_mutable_branch_ref = TRUE
--
-- TEST and PROD should normally deploy immutable refs through GitHub Actions.
-- If a customer validates protected tags in their account, the SQL-only path
-- can be adapted to tags:
--   deploy_environment = 'TEST'
--   deploy_role = 'SNOWDBT_TEST_DEPLOYER'
--   execute_role = 'SNOWDBT_TEST_RUNNER'
--   deploy_database = 'SNOWDBT_TEST'
--   deploy_warehouse = 'SNOWDBT_TEST_WH'
--   deploy_target = 'test'
--   dbt_project_fqn = 'SNOWDBT_TEST.DBT_PROJECTS.SNOWDBT'
--   git_ref_type = 'tags'
--   git_ref_name = 'release-2026-04-28'
--   run_args = 'run --target test'
--   test_args = 'test --target test'
--
-- For PROD use:
--   deploy_environment = 'PROD'
--   deploy_role = 'SNOWDBT_PROD_DEPLOYER'
--   execute_role = 'SNOWDBT_PROD_RUNNER'
--   deploy_database = 'SNOWDBT_PROD'
--   deploy_warehouse = 'SNOWDBT_PROD_WH'
--   deploy_target = 'prod'
--   dbt_project_fqn = 'SNOWDBT_PROD.DBT_PROJECTS.SNOWDBT'
--   git_ref_type = 'tags'
--   git_ref_name = 'release-2026-04-28'
--   run_args = 'run --target prod'
--   test_args = 'test --target prod'
--
-- The dbt project uses target-specific date windows for TPC-H scale control.
-- If you change those vars, rebuild snapshots and incremental marts with a
-- full refresh or by dropping the affected schemas first.
USE ROLE IDENTIFIER($deploy_role);
USE WAREHOUSE IDENTIFIER($deploy_warehouse);
USE DATABASE IDENTIFIER($deploy_database);
USE SCHEMA IDENTIFIER($deploy_schema);

SELECT IFF(
  $git_ref_type IN ('branches', 'tags', 'commits')
  AND $git_ref_name NOT LIKE '<%'
  AND ($git_ref_type != 'commits' OR REGEXP_LIKE($git_ref_name, '^[0-9A-Fa-f]{40}$'))
  AND ($git_ref_type != 'branches' OR ($allow_mutable_branch_ref AND UPPER($deploy_environment) = 'DEV')),
  'OK',
  TO_VARCHAR(TO_NUMBER('Invalid git_ref_type/git_ref_name for this deploy. Branches require allow_mutable_branch_ref=TRUE and deploy_environment=DEV; commit hashes must be 40 hex characters.'))
) AS git_ref_validation;

ALTER GIT REPOSITORY IDENTIFIER($git_repository_fqn) FETCH;

EXECUTE IMMEDIATE $create_project_sql;
EXECUTE IMMEDIATE $add_version_sql;
EXECUTE IMMEDIATE $alter_project_sql;

GRANT USAGE, MONITOR ON DBT PROJECT IDENTIFIER($dbt_project_fqn) TO ROLE IDENTIFIER($execute_role);

USE ROLE IDENTIFIER($execute_role);
USE WAREHOUSE IDENTIFIER($deploy_warehouse);
USE DATABASE IDENTIFIER($deploy_database);
USE SCHEMA IDENTIFIER($deploy_schema);

EXECUTE DBT PROJECT IDENTIFIER($dbt_project_fqn)
  DBT_VERSION = $dbt_version
  ARGS = $run_args;

EXECUTE DBT PROJECT IDENTIFIER($dbt_project_fqn)
  DBT_VERSION = $dbt_version
  ARGS = $test_args;

EXECUTE IMMEDIATE $show_projects_sql;
EXECUTE IMMEDIATE $describe_project_sql;
EXECUTE IMMEDIATE $show_versions_sql;
