#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

full_image_url="$(image_url)"
deploy_sql="$SNOWDAG_WORK_DIR/deploy_service.sql"
airflow_credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env"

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

{
  shell_assignment AIRFLOW_ADMIN_USERNAME "$AIRFLOW_ADMIN_USERNAME"
  shell_assignment AIRFLOW_ADMIN_PASSWORD "$AIRFLOW_ADMIN_PASSWORD"
  shell_assignment AIRFLOW_ADMIN_EMAIL "$AIRFLOW_ADMIN_EMAIL"
  shell_assignment AIRFLOW__WEBSERVER__SECRET_KEY "$AIRFLOW__WEBSERVER__SECRET_KEY"
} > "$airflow_credentials_file"
chmod 600 "$airflow_credentials_file"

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

snow_sql -f "$deploy_sql"
echo "Airflow credentials: $airflow_credentials_file"
