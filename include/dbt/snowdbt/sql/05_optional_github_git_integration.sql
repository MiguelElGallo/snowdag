SET bootstrap_role = 'CUSTOMER_PROVISIONER_ROLE';
SET admin_role = 'SNOWDBT_ADMIN';
SET developer_role = 'SNOWDBT_DEVELOPER';
SET ci_role = 'SNOWDBT_CI';
SET test_deployer_role = 'SNOWDBT_TEST_DEPLOYER';
SET prod_deployer_role = 'SNOWDBT_PROD_DEPLOYER';
SET dev_database = 'SNOWDBT_DEV';
SET integrations_schema = 'INTEGRATIONS';
SET integrations_schema_fqn = 'SNOWDBT_DEV.INTEGRATIONS';
SET repo_url = 'https://github.com/MiguelElGallo/snowdbt.git';
SET git_allowed_prefix = 'https://github.com/MiguelElGallo/snowdbt.git';
SET git_api_integration = 'SNOWDBT_GITHUB_API_INTEGRATION';
SET git_repository = 'SNOWDBT_GIT_REPOSITORY';
SET git_repository_fqn = 'SNOWDBT_DEV.INTEGRATIONS.SNOWDBT_GIT_REPOSITORY';
SET dbt_project_name = 'SNOWDBT';
SET dbt_project_branch = 'main';
SET dbt_project_root = '';
SET create_git_repository_sql = 'CREATE GIT REPOSITORY IF NOT EXISTS ' || $git_repository || ' ORIGIN = ''' || $repo_url || ''' API_INTEGRATION = ' || $git_api_integration;

-- Optional Snowflake Git setup for a public GitHub repository.
-- Run this only if deployments will use Snowflake Git repository objects
-- instead of the GitHub Actions Snowflake CLI upload path.
--
-- Required executor privileges:
-- - CREATE INTEGRATION on the account, or ownership of this integration.
-- - MANAGE GRANTS, or ownership/grant option on the created integration.
-- - CREATE GIT REPOSITORY on the target schema.
USE ROLE IDENTIFIER($bootstrap_role);

CREATE API INTEGRATION IF NOT EXISTS IDENTIFIER($git_api_integration)
  API_PROVIDER = git_https_api
  API_ALLOWED_PREFIXES = ($git_allowed_prefix)
  API_USER_AUTHENTICATION = (TYPE = SNOWFLAKE_GITHUB_APP)
  ENABLED = TRUE
  COMMENT = 'SnowDBT public GitHub repository access through the Snowflake GitHub App.';

ALTER API INTEGRATION IDENTIFIER($git_api_integration) SET
  API_ALLOWED_PREFIXES = ($git_allowed_prefix),
  ENABLED = TRUE;

GRANT USAGE ON INTEGRATION IDENTIFIER($git_api_integration) TO ROLE IDENTIFIER($admin_role);
GRANT USAGE ON INTEGRATION IDENTIFIER($git_api_integration) TO ROLE IDENTIFIER($developer_role);
GRANT USAGE ON INTEGRATION IDENTIFIER($git_api_integration) TO ROLE IDENTIFIER($ci_role);
GRANT USAGE ON INTEGRATION IDENTIFIER($git_api_integration) TO ROLE IDENTIFIER($test_deployer_role);
GRANT USAGE ON INTEGRATION IDENTIFIER($git_api_integration) TO ROLE IDENTIFIER($prod_deployer_role);

USE ROLE IDENTIFIER($admin_role);
USE DATABASE IDENTIFIER($dev_database);
USE SCHEMA IDENTIFIER($integrations_schema);

EXECUTE IMMEDIATE $create_git_repository_sql;

ALTER GIT REPOSITORY IDENTIFIER($git_repository) FETCH;

GRANT READ ON GIT REPOSITORY IDENTIFIER($git_repository_fqn) TO ROLE IDENTIFIER($developer_role);
GRANT READ, WRITE ON GIT REPOSITORY IDENTIFIER($git_repository_fqn) TO ROLE IDENTIFIER($ci_role);
GRANT READ, WRITE ON GIT REPOSITORY IDENTIFIER($git_repository_fqn) TO ROLE IDENTIFIER($test_deployer_role);
GRANT READ, WRITE ON GIT REPOSITORY IDENTIFIER($git_repository_fqn) TO ROLE IDENTIFIER($prod_deployer_role);
