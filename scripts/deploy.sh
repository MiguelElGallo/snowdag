#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

full_image_url="$(image_url)"
deploy_sql="$SNOWDAG_WORK_DIR/deploy_service.sql"
airflow_credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env"
pending_airflow_credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env.pending"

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

shell_assignment() {
  printf "%s=%q\n" "$1" "$2"
}

sed_escape() {
  printf "%s" "$1" | sed -e 's/[&|\\]/\\&/g'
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

configured_airflow_admin_username="${AIRFLOW_ADMIN_USERNAME:-}"
configured_airflow_admin_password="${AIRFLOW_ADMIN_PASSWORD:-}"
configured_airflow_admin_email="${AIRFLOW_ADMIN_EMAIL:-}"
configured_airflow_webserver_secret_key="${AIRFLOW__WEBSERVER__SECRET_KEY:-}"

if [[ -z "$configured_airflow_admin_password" || -z "$configured_airflow_webserver_secret_key" ]]; then
  if [[ -f "$airflow_credentials_file" ]]; then
    # shellcheck disable=SC1090
    source "$airflow_credentials_file"
  fi
fi

AIRFLOW_ADMIN_USERNAME="${configured_airflow_admin_username:-${AIRFLOW_ADMIN_USERNAME:-snowdag}}"
AIRFLOW_ADMIN_PASSWORD="${configured_airflow_admin_password:-${AIRFLOW_ADMIN_PASSWORD:-$(generate_secret)}}"
AIRFLOW_ADMIN_EMAIL="${configured_airflow_admin_email:-${AIRFLOW_ADMIN_EMAIL:-snowdag@example.com}}"
AIRFLOW__WEBSERVER__SECRET_KEY="${configured_airflow_webserver_secret_key:-${AIRFLOW__WEBSERVER__SECRET_KEY:-$(generate_secret)}}"

validate_service_env_value AIRFLOW_ADMIN_USERNAME "$AIRFLOW_ADMIN_USERNAME"
validate_service_env_value AIRFLOW_ADMIN_PASSWORD "$AIRFLOW_ADMIN_PASSWORD"
validate_service_env_value AIRFLOW_ADMIN_EMAIL "$AIRFLOW_ADMIN_EMAIL"
validate_service_env_value AIRFLOW__WEBSERVER__SECRET_KEY "$AIRFLOW__WEBSERVER__SECRET_KEY"

{
  shell_assignment AIRFLOW_ADMIN_USERNAME "$AIRFLOW_ADMIN_USERNAME"
  shell_assignment AIRFLOW_ADMIN_PASSWORD "$AIRFLOW_ADMIN_PASSWORD"
  shell_assignment AIRFLOW_ADMIN_EMAIL "$AIRFLOW_ADMIN_EMAIL"
  shell_assignment AIRFLOW__WEBSERVER__SECRET_KEY "$AIRFLOW__WEBSERVER__SECRET_KEY"
} > "$pending_airflow_credentials_file"
chmod 600 "$pending_airflow_credentials_file"

{
  echo "USE ROLE ACCOUNTADMIN;"
  echo "SET current_snowdag_user = (SELECT CURRENT_USER());"
  echo "GRANT ROLE SNOWDAG_SERVICE_ROLE TO USER IDENTIFIER(\$current_snowdag_user);"
  echo "USE ROLE SNOWDAG_SERVICE_ROLE;"
  echo "DROP SERVICE IF EXISTS SNOWDAG_APP_DB.SERVICES.AIRFLOW;"
  echo "CREATE SERVICE SNOWDAG_APP_DB.SERVICES.AIRFLOW"
  echo "  IN COMPUTE POOL SNOWDAG_POOL"
  echo "  FROM SPECIFICATION \$\$"
  sed \
    -e "s|{{ image }}|$(sed_escape "$full_image_url")|g" \
    -e "s|{{ airflow_admin_username }}|$(sed_escape "$AIRFLOW_ADMIN_USERNAME")|g" \
    -e "s|{{ airflow_admin_password }}|$(sed_escape "$AIRFLOW_ADMIN_PASSWORD")|g" \
    -e "s|{{ airflow_admin_email }}|$(sed_escape "$AIRFLOW_ADMIN_EMAIL")|g" \
    -e "s|{{ airflow_webserver_secret_key }}|$(sed_escape "$AIRFLOW__WEBSERVER__SECRET_KEY")|g" \
    deploy/service_spec.template.yml
  echo "\$\$"
  echo "  MIN_INSTANCES = 1"
  echo "  MAX_INSTANCES = 1"
  echo "  QUERY_WAREHOUSE = SNOWDAG_WH"
  echo "  AUTO_RESUME = TRUE"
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
