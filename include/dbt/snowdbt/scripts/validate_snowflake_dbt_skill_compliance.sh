#!/usr/bin/env bash
set -euo pipefail

failures=0

check_no_match() {
  local description="$1"
  local pattern="$2"
  shift 2
  if rg -nU "$pattern" "$@" >/tmp/snowdbt_compliance_match.txt 2>/dev/null; then
    echo "FAIL: ${description}"
    cat /tmp/snowdbt_compliance_match.txt
    failures=$((failures + 1))
  else
    echo "OK: ${description}"
  fi
}

check_match() {
  local description="$1"
  local pattern="$2"
  shift 2
  if rg -nU "$pattern" "$@" >/dev/null 2>/dev/null; then
    echo "OK: ${description}"
  else
    echo "FAIL: ${description}"
    failures=$((failures + 1))
  fi
}

check_no_match \
  "Do not run Snowflake-native dbt execute with --dbt-version; use SQL EXECUTE DBT PROJECT for per-run DBT_VERSION." \
  "snow dbt execute[^\\n]*--dbt-version|--dbt-version[^\\n]*snow dbt execute" \
  .github sql docs README.md

check_no_match \
  "Do not use unqualified INFORMATION_SCHEMA.DBT_PROJECT_EXECUTION_HISTORY." \
  "FROM TABLE\\(INFORMATION_SCHEMA\\.DBT_PROJECT_EXECUTION_HISTORY\\(" \
  .github sql docs README.md

check_no_match \
  "Do not generate docs through snow dbt execute." \
  "snow dbt execute[^\\n]*(docs generate|docs|generate)" \
  .github sql docs README.md

check_no_match \
  "Deployable profiles.yml must not use env_var(), password, authenticator, private keys, or tokens." \
  "env_var\\(|password:|authenticator:|private_key|token:" \
  profiles.yml dbt_project.yml models macros snapshots

check_match \
  "dbt Project task script specifies a warehouse." \
  "CREATE OR ALTER TASK[\\s\\S]*WAREHOUSE\\s*=" \
  sql/15_optional_scheduled_dbt_tasks.sql

check_match \
  "Monitoring SQL includes mandatory SCHEMA_NAME filtering." \
  "SCHEMA_NAME\\s*=" \
  sql/30_monitor_dbt_project_operations.sql docs/operations-runbook.md .github/workflows/snowflake-dbt.yml

check_match \
  "Monitoring SQL uses database-qualified DBT_PROJECT_EXECUTION_HISTORY." \
  "\\.INFORMATION_SCHEMA\\.DBT_PROJECT_EXECUTION_HISTORY\\(" \
  sql/30_monitor_dbt_project_operations.sql docs/operations-runbook.md .github/workflows/snowflake-dbt.yml

check_match \
  "SQL examples put DBT_VERSION before ARGS." \
  "DBT_VERSION\\s*=.*\\n\\s*ARGS\\s*=" \
  sql/10_deploy_dbt_project_from_git.sql sql/15_optional_scheduled_dbt_tasks.sql sql/30_monitor_dbt_project_operations.sql docs/operations-runbook.md

rm -f /tmp/snowdbt_compliance_match.txt

if [ "$failures" -ne 0 ]; then
  echo "${failures} compliance check(s) failed."
  exit 1
fi

echo "Snowflake dbt project skill compliance checks passed."
