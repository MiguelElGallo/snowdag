#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

full_image_url="$(image_url)"
deploy_sql="$SNOWDAG_WORK_DIR/deploy_service.sql"
airflow_credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env"
pending_airflow_credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env.pending"
metadata_secrets_file="$SNOWDAG_WORK_DIR/metadata_credentials.env"

cleanup_deploy_artifacts() {
  rm -f "$pending_airflow_credentials_file" "$deploy_sql"
}

trap cleanup_deploy_artifacts EXIT

generate_secret() {
  if command -v python3 >/dev/null 2>&1; then
    python3 - <<'PY'
import secrets

print(secrets.token_urlsafe(32))
PY
    return
  fi

  if command -v openssl >/dev/null 2>&1; then
    openssl rand -base64 32
    return
  fi

  echo "Install python3 or openssl so deploy can generate Airflow credentials." >&2
  exit 1
}

generate_fernet_key() {
  if ! command -v python3 >/dev/null 2>&1; then
    echo "Install python3 so deploy can generate an Airflow Fernet key." >&2
    exit 1
  fi

  python3 - <<'PY'
import base64
import os

print(base64.urlsafe_b64encode(os.urandom(32)).decode("ascii"))
PY
}

shell_assignment() {
  printf "%s=%q\n" "$1" "$2"
}

sql_literal() {
  local value="$1"
  printf "'%s'" "${value//\'/\'\'}"
}

sed_escape() {
  printf "%s" "$1" | sed -e 's/[&|\\]/\\&/g'
}

read_secret_value() {
  local name="$1"
  local file_name="${name}_FILE"
  local value="${!name:-}"
  local file_value="${!file_name:-}"

  if [[ -n "$value" && -n "$file_value" ]]; then
    echo "Both $name and $file_name are set. Use only one." >&2
    exit 1
  fi

  if [[ -n "$file_value" ]]; then
    if [[ ! -r "$file_value" ]]; then
      echo "$file_name points to an unreadable file: $file_value" >&2
      exit 1
    fi
    value="$(<"$file_value")"
  fi

  printf "%s" "$value"
}

validate_service_env_value() {
  local name="$1"
  local value="$2"

  case "$value" in
    *\"* | *\\* | *$'\n'* | *$'\r'*)
      echo "$name contains a quote, backslash, or newline that cannot be safely rendered into the service spec." >&2
      echo "Use a URL-safe value, or leave it unset so deploy can generate one." >&2
      exit 1
      ;;
  esac
}

validate_unquoted_identifier() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[A-Za-z_][A-Za-z0-9_$]*$ ]]; then
    echo "$name must be an unquoted Snowflake identifier. Got: $value" >&2
    exit 1
  fi
}

validate_required_metadata_config() {
  local missing=()

  [[ -n "$SNOWDAG_POSTGRES_HOST" ]] || missing+=("SNOWDAG_POSTGRES_HOST")
  [[ -n "$SNOWDAG_POSTGRES_PORT" ]] || missing+=("SNOWDAG_POSTGRES_PORT")
  [[ -n "$SNOWDAG_POSTGRES_DATABASE" ]] || missing+=("SNOWDAG_POSTGRES_DATABASE")
  [[ -n "$SNOWDAG_POSTGRES_USER" ]] || missing+=("SNOWDAG_POSTGRES_USER")
  [[ -n "$SNOWDAG_POSTGRES_PASSWORD" ]] || missing+=("SNOWDAG_POSTGRES_PASSWORD or SNOWDAG_POSTGRES_PASSWORD_FILE")

  if [[ "${#missing[@]}" -gt 0 ]]; then
    cat >&2 <<EOF
SnowDAG now requires an Airflow metadata database backed by Snowflake Postgres.
Missing: ${missing[*]}

Provision a managed Snowflake Postgres instance with restrictive ingress, create
the Airflow metadata database/user, then set the SNOWDAG_POSTGRES_* variables in
.env. The deploy script refuses to fall back to SQLite. Open 0.0.0.0/0
Postgres ingress is only allowed by the metadata bootstrap script when
SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS=true is set explicitly for a temporary lab.
EOF
    exit 1
  fi

  if [[ "$SNOWDAG_POSTGRES_SSLMODE" != "require" && "$SNOWDAG_POSTGRES_SSLMODE" != "verify-ca" && "$SNOWDAG_POSTGRES_SSLMODE" != "verify-full" ]]; then
    echo "SNOWDAG_POSTGRES_SSLMODE must be require, verify-ca, or verify-full for Snowflake Postgres." >&2
    exit 1
  fi

  validate_unquoted_identifier SNOWDAG_AIRFLOW_METADATA_EAI "$SNOWDAG_AIRFLOW_METADATA_EAI"
  validate_unquoted_identifier SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE "$SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE"

  if [[ "$SNOWDAG_POSTGRES_NETWORK_RULE_TYPE" != "HOST_PORT" && "$SNOWDAG_POSTGRES_NETWORK_RULE_TYPE" != "PRIVATE_HOST_PORT" ]]; then
    echo "SNOWDAG_POSTGRES_NETWORK_RULE_TYPE must be HOST_PORT or PRIVATE_HOST_PORT." >&2
    exit 1
  fi

  if [[ "$SNOWDAG_POSTGRES_USE_EAI" != "true" && "$SNOWDAG_POSTGRES_USE_EAI" != "false" ]]; then
    echo "SNOWDAG_POSTGRES_USE_EAI must be true or false." >&2
    exit 1
  fi

  if [[ "$SNOWDAG_DIAGNOSTIC_NO_EAI" != "true" && "$SNOWDAG_DIAGNOSTIC_NO_EAI" != "false" ]]; then
    echo "SNOWDAG_DIAGNOSTIC_NO_EAI must be true or false." >&2
    exit 1
  fi

  if [[ "$SNOWDAG_POSTGRES_USE_EAI" == "false" && "$SNOWDAG_DIAGNOSTIC_NO_EAI" != "true" ]]; then
    cat >&2 <<EOF
SNOWDAG_POSTGRES_USE_EAI=false can create a service that cannot reach Snowflake
Postgres from SPCS. Set SNOWDAG_DIAGNOSTIC_NO_EAI=true only when intentionally
testing a limited account, and do not treat that deployment as a release pass.
EOF
    exit 1
  fi
}

configured_airflow_admin_username="${AIRFLOW_ADMIN_USERNAME:-}"
configured_airflow_admin_password="${AIRFLOW_ADMIN_PASSWORD:-}"
configured_airflow_admin_email="${AIRFLOW_ADMIN_EMAIL:-}"
configured_airflow_webserver_secret_key="${AIRFLOW__WEBSERVER__SECRET_KEY:-}"
configured_airflow_fernet_key="${AIRFLOW__CORE__FERNET_KEY:-}"

if [[ -z "$configured_airflow_admin_password" || -z "$configured_airflow_webserver_secret_key" || -z "$configured_airflow_fernet_key" ]]; then
  if [[ -f "$airflow_credentials_file" ]]; then
    # shellcheck disable=SC1090
    source "$airflow_credentials_file"
  fi
fi

AIRFLOW_ADMIN_USERNAME="${configured_airflow_admin_username:-${AIRFLOW_ADMIN_USERNAME:-snowdag}}"
AIRFLOW_ADMIN_PASSWORD="${configured_airflow_admin_password:-${AIRFLOW_ADMIN_PASSWORD:-$(generate_secret)}}"
AIRFLOW_ADMIN_EMAIL="${configured_airflow_admin_email:-${AIRFLOW_ADMIN_EMAIL:-snowdag@example.com}}"
AIRFLOW__WEBSERVER__SECRET_KEY="${configured_airflow_webserver_secret_key:-${AIRFLOW__WEBSERVER__SECRET_KEY:-$(generate_secret)}}"
AIRFLOW__CORE__FERNET_KEY="${configured_airflow_fernet_key:-${AIRFLOW__CORE__FERNET_KEY:-$(generate_fernet_key)}}"
SNOWDAG_POSTGRES_PASSWORD="$(read_secret_value SNOWDAG_POSTGRES_PASSWORD)"

validate_service_env_value AIRFLOW_ADMIN_USERNAME "$AIRFLOW_ADMIN_USERNAME"
validate_service_env_value AIRFLOW_ADMIN_EMAIL "$AIRFLOW_ADMIN_EMAIL"
validate_service_env_value SNOWDAG_POSTGRES_HOST "$SNOWDAG_POSTGRES_HOST"
validate_service_env_value SNOWDAG_POSTGRES_PORT "$SNOWDAG_POSTGRES_PORT"
validate_service_env_value SNOWDAG_POSTGRES_DATABASE "$SNOWDAG_POSTGRES_DATABASE"
validate_service_env_value SNOWDAG_POSTGRES_SSLMODE "$SNOWDAG_POSTGRES_SSLMODE"
validate_service_env_value SNOWDAG_POSTGRES_SSLROOTCERT "$SNOWDAG_POSTGRES_SSLROOTCERT"
validate_service_env_value SNOWDAG_POSTGRES_NETWORK_RULE_TYPE "$SNOWDAG_POSTGRES_NETWORK_RULE_TYPE"
validate_service_env_value SNOWDAG_POSTGRES_USE_EAI "$SNOWDAG_POSTGRES_USE_EAI"
validate_service_env_value SNOWDAG_DIAGNOSTIC_NO_EAI "$SNOWDAG_DIAGNOSTIC_NO_EAI"
validate_required_metadata_config

airflow_admin_secret="${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_SECRET_SCHEMA}.AIRFLOW_ADMIN"
airflow_webserver_secret="${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_SECRET_SCHEMA}.AIRFLOW_WEBSERVER_SECRET_KEY"
airflow_fernet_secret="${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_SECRET_SCHEMA}.AIRFLOW_FERNET_KEY"
postgres_secret="${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_SECRET_SCHEMA}.AIRFLOW_METADATA_POSTGRES"
postgres_egress_rule="${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_NETWORKING_SCHEMA}.${SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE}"

{
  shell_assignment AIRFLOW_ADMIN_USERNAME "$AIRFLOW_ADMIN_USERNAME"
  shell_assignment AIRFLOW_ADMIN_PASSWORD "$AIRFLOW_ADMIN_PASSWORD"
  shell_assignment AIRFLOW_ADMIN_EMAIL "$AIRFLOW_ADMIN_EMAIL"
  shell_assignment AIRFLOW__WEBSERVER__SECRET_KEY "$AIRFLOW__WEBSERVER__SECRET_KEY"
  shell_assignment AIRFLOW__CORE__FERNET_KEY "$AIRFLOW__CORE__FERNET_KEY"
} > "$pending_airflow_credentials_file"
chmod 600 "$pending_airflow_credentials_file"

{
  shell_assignment SNOWDAG_POSTGRES_HOST "$SNOWDAG_POSTGRES_HOST"
  shell_assignment SNOWDAG_POSTGRES_PORT "$SNOWDAG_POSTGRES_PORT"
  shell_assignment SNOWDAG_POSTGRES_DATABASE "$SNOWDAG_POSTGRES_DATABASE"
  shell_assignment SNOWDAG_POSTGRES_USER "$SNOWDAG_POSTGRES_USER"
  shell_assignment SNOWDAG_POSTGRES_SSLMODE "$SNOWDAG_POSTGRES_SSLMODE"
  shell_assignment SNOWDAG_POSTGRES_NETWORK_RULE_TYPE "$SNOWDAG_POSTGRES_NETWORK_RULE_TYPE"
  shell_assignment SNOWDAG_POSTGRES_USE_EAI "$SNOWDAG_POSTGRES_USE_EAI"
  shell_assignment SNOWDAG_DIAGNOSTIC_NO_EAI "$SNOWDAG_DIAGNOSTIC_NO_EAI"
  shell_assignment SNOWDAG_AIRFLOW_METADATA_EAI "$SNOWDAG_AIRFLOW_METADATA_EAI"
} > "$metadata_secrets_file"
chmod 600 "$metadata_secrets_file"

{
  echo "USE ROLE ACCOUNTADMIN;"
  echo "CREATE OR REPLACE SECRET ${airflow_admin_secret}"
  echo "  TYPE = PASSWORD"
  echo "  USERNAME = $(sql_literal "$AIRFLOW_ADMIN_USERNAME")"
  echo "  PASSWORD = $(sql_literal "$AIRFLOW_ADMIN_PASSWORD")"
  echo "  COMMENT = 'Airflow web admin credentials for SnowDAG.';"
  echo "CREATE OR REPLACE SECRET ${airflow_webserver_secret}"
  echo "  TYPE = GENERIC_STRING"
  echo "  SECRET_STRING = $(sql_literal "$AIRFLOW__WEBSERVER__SECRET_KEY")"
  echo "  COMMENT = 'Airflow webserver secret key for SnowDAG.';"
  echo "CREATE OR REPLACE SECRET ${airflow_fernet_secret}"
  echo "  TYPE = GENERIC_STRING"
  echo "  SECRET_STRING = $(sql_literal "$AIRFLOW__CORE__FERNET_KEY")"
  echo "  COMMENT = 'Airflow Fernet key for SnowDAG metadata encryption.';"
  echo "CREATE OR REPLACE SECRET ${postgres_secret}"
  echo "  TYPE = PASSWORD"
  echo "  USERNAME = $(sql_literal "$SNOWDAG_POSTGRES_USER")"
  echo "  PASSWORD = $(sql_literal "$SNOWDAG_POSTGRES_PASSWORD")"
  echo "  COMMENT = 'Airflow metadata Postgres credentials for SnowDAG.';"
  if [[ "$SNOWDAG_POSTGRES_USE_EAI" == "true" ]]; then
    echo "CREATE OR REPLACE NETWORK RULE ${postgres_egress_rule}"
    echo "  MODE = EGRESS"
    echo "  TYPE = ${SNOWDAG_POSTGRES_NETWORK_RULE_TYPE}"
    echo "  VALUE_LIST = ($(sql_literal "${SNOWDAG_POSTGRES_HOST}:${SNOWDAG_POSTGRES_PORT}"));"
    echo "CREATE OR REPLACE EXTERNAL ACCESS INTEGRATION ${SNOWDAG_AIRFLOW_METADATA_EAI}"
    echo "  ALLOWED_NETWORK_RULES = (${postgres_egress_rule})"
    echo "  ALLOWED_AUTHENTICATION_SECRETS = (${postgres_secret})"
    echo "  ENABLED = TRUE;"
    echo "GRANT USAGE ON INTEGRATION ${SNOWDAG_AIRFLOW_METADATA_EAI} TO ROLE ${SNOWDAG_SERVICE_ROLE};"
  fi
  echo "GRANT READ ON SECRET ${airflow_admin_secret} TO ROLE ${SNOWDAG_SERVICE_ROLE};"
  echo "GRANT READ ON SECRET ${airflow_webserver_secret} TO ROLE ${SNOWDAG_SERVICE_ROLE};"
  echo "GRANT READ ON SECRET ${airflow_fernet_secret} TO ROLE ${SNOWDAG_SERVICE_ROLE};"
  echo "GRANT READ ON SECRET ${postgres_secret} TO ROLE ${SNOWDAG_SERVICE_ROLE};"
  echo "SET current_snowdag_user = (SELECT CURRENT_USER());"
  echo "GRANT ROLE SNOWDAG_SERVICE_ROLE TO USER IDENTIFIER(\$current_snowdag_user);"
  echo "USE ROLE SNOWDAG_SERVICE_ROLE;"
  echo "DROP SERVICE IF EXISTS SNOWDAG_APP_DB.SERVICES.AIRFLOW;"
  echo "CREATE SERVICE SNOWDAG_APP_DB.SERVICES.AIRFLOW"
  echo "  IN COMPUTE POOL SNOWDAG_POOL"
  echo "  FROM SPECIFICATION \$\$"
  sed \
    -e "s|{{ image }}|$(sed_escape "$full_image_url")|g" \
    -e "s|{{ airflow_admin_email }}|$(sed_escape "$AIRFLOW_ADMIN_EMAIL")|g" \
    -e "s|{{ postgres_host }}|$(sed_escape "$SNOWDAG_POSTGRES_HOST")|g" \
    -e "s|{{ postgres_port }}|$(sed_escape "$SNOWDAG_POSTGRES_PORT")|g" \
    -e "s|{{ postgres_database }}|$(sed_escape "$SNOWDAG_POSTGRES_DATABASE")|g" \
    -e "s|{{ postgres_sslmode }}|$(sed_escape "$SNOWDAG_POSTGRES_SSLMODE")|g" \
    -e "s|{{ postgres_sslrootcert }}|$(sed_escape "$SNOWDAG_POSTGRES_SSLROOTCERT")|g" \
    -e "s|{{ airflow_admin_secret }}|$(sed_escape "$airflow_admin_secret")|g" \
    -e "s|{{ airflow_webserver_secret }}|$(sed_escape "$airflow_webserver_secret")|g" \
    -e "s|{{ airflow_fernet_secret }}|$(sed_escape "$airflow_fernet_secret")|g" \
    -e "s|{{ postgres_secret }}|$(sed_escape "$postgres_secret")|g" \
    deploy/service_spec.template.yml
  echo "\$\$"
  if [[ "$SNOWDAG_POSTGRES_USE_EAI" == "true" ]]; then
    echo "  EXTERNAL_ACCESS_INTEGRATIONS = (${SNOWDAG_AIRFLOW_METADATA_EAI})"
  fi
  echo "  AUTO_RESUME = TRUE"
  echo "  MIN_INSTANCES = 1"
  echo "  MAX_INSTANCES = 1"
  echo "  QUERY_WAREHOUSE = SNOWDAG_WH"
  echo "  COMMENT = 'Airflow, dbt, and Snowpark demo for snowdag.';"
  echo "USE ROLE ACCOUNTADMIN;"
  echo "USE WAREHOUSE SNOWDAG_WH;"
  echo "INSERT INTO SNOWDAG_APP_DB.OPERATIONS.DEPLOYMENTS (DEPLOYED_AT, IMAGE)"
  echo "SELECT CURRENT_TIMESTAMP(), '$full_image_url';"
  echo "GRANT SERVICE ROLE SNOWDAG_APP_DB.SERVICES.AIRFLOW!ALL_ENDPOINTS_USAGE TO ROLE SNOWDAG_VIEWER;"
  echo "SHOW SERVICES LIKE 'AIRFLOW' IN SCHEMA SNOWDAG_APP_DB.SERVICES;"
  echo "SHOW ENDPOINTS IN SERVICE SNOWDAG_APP_DB.SERVICES.AIRFLOW;"
} > "$deploy_sql"

snow_sql --silent -f "$deploy_sql"
mv "$pending_airflow_credentials_file" "$airflow_credentials_file"
echo "Airflow credentials: .snowdag/airflow_credentials.env"
echo "Airflow metadata database config: .snowdag/metadata_credentials.env"
