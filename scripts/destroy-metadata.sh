#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

destroy_sql="$SNOWDAG_WORK_DIR/destroy_metadata.sql"

validate_identifier() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[A-Za-z_][A-Za-z0-9_$]*$ ]]; then
    echo "$name must be an unquoted Snowflake identifier. Got: $value" >&2
    exit 1
  fi
}

validate_identifier SNOWDAG_DATABASE "$SNOWDAG_DATABASE"
validate_identifier SNOWDAG_SECURITY_DATABASE "$SNOWDAG_SECURITY_DATABASE"
validate_identifier SNOWDAG_POSTGRES_INSTANCE "$SNOWDAG_POSTGRES_INSTANCE"
validate_identifier SNOWDAG_POSTGRES_NETWORK_POLICY "$SNOWDAG_POSTGRES_NETWORK_POLICY"
validate_identifier SNOWDAG_AIRFLOW_METADATA_EAI "$SNOWDAG_AIRFLOW_METADATA_EAI"

if [[ "$SNOWDAG_POSTGRES_MANAGED_BY_SNOWDAG" != "true" ]]; then
  if [[ "${SNOWDAG_DESTROY_METADATA_CONFIRM:-}" != "$SNOWDAG_POSTGRES_INSTANCE" ]]; then
    cat >&2 <<EOF
Refusing to drop ${SNOWDAG_POSTGRES_INSTANCE} because the local metadata config
does not mark it as SnowDAG-managed.

If this is an operator-provided or shared Snowflake Postgres instance, do not use
make destroy-metadata. If you really own this metadata instance and want to
delete Airflow history, rerun with:

  SNOWDAG_DESTROY_METADATA_CONFIRM=${SNOWDAG_POSTGRES_INSTANCE} make destroy-metadata
EOF
    exit 1
  fi
fi

cat > "$destroy_sql" <<SQL
USE ROLE ACCOUNTADMIN;

DROP SERVICE IF EXISTS ${SNOWDAG_DATABASE}.SERVICES.AIRFLOW;
DROP EXTERNAL ACCESS INTEGRATION IF EXISTS ${SNOWDAG_AIRFLOW_METADATA_EAI};
DROP POSTGRES INSTANCE IF EXISTS ${SNOWDAG_POSTGRES_INSTANCE};
DROP NETWORK POLICY IF EXISTS ${SNOWDAG_POSTGRES_NETWORK_POLICY};
DROP DATABASE IF EXISTS ${SNOWDAG_SECURITY_DATABASE};

SHOW POSTGRES INSTANCES LIKE '${SNOWDAG_POSTGRES_INSTANCE}';
SHOW DATABASES LIKE '${SNOWDAG_SECURITY_DATABASE}';
SQL

snow_sql -f "$destroy_sql"
