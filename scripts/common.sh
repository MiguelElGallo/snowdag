#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

SNOWDAG_WORK_DIR="$ROOT_DIR/.snowdag"
mkdir -p "$SNOWDAG_WORK_DIR"

if [[ -f "$SNOWDAG_WORK_DIR/postgres_airflow.env" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "$SNOWDAG_WORK_DIR/postgres_airflow.env"
  set +a
fi

if [[ -f .env ]]; then
  set -a
  # shellcheck disable=SC1091
  source .env
  set +a
fi

SNOWFLAKE_CONNECTION="${SNOWFLAKE_CONNECTION:-}"
SNOWDAG_IMAGE_TAG="${SNOWDAG_IMAGE_TAG:-dev}"
SNOWDAG_IMAGE_NAME="${SNOWDAG_IMAGE_NAME:-snowdag-airflow}"
SNOWDAG_DATABASE="${SNOWDAG_DATABASE:-SNOWDAG_APP_DB}"
SNOWDAG_SECURITY_DATABASE="${SNOWDAG_SECURITY_DATABASE:-SNOWDAG_SECURITY_DB}"
SNOWDAG_SECURITY_SECRET_SCHEMA="${SNOWDAG_SECURITY_SECRET_SCHEMA:-SECRETS}"
SNOWDAG_SECURITY_NETWORKING_SCHEMA="${SNOWDAG_SECURITY_NETWORKING_SCHEMA:-NETWORKING}"
SNOWDAG_WAREHOUSE="${SNOWDAG_WAREHOUSE:-SNOWDAG_WH}"
SNOWDAG_COMPUTE_POOL="${SNOWDAG_COMPUTE_POOL:-SNOWDAG_POOL}"
SNOWDAG_SERVICE_ROLE="${SNOWDAG_SERVICE_ROLE:-SNOWDAG_SERVICE_ROLE}"
SNOWDAG_POSTGRES_INSTANCE="${SNOWDAG_POSTGRES_INSTANCE:-SNOWDAG_AIRFLOW_METADATA}"
SNOWDAG_POSTGRES_HOST="${SNOWDAG_POSTGRES_HOST:-}"
SNOWDAG_POSTGRES_PORT="${SNOWDAG_POSTGRES_PORT:-5432}"
SNOWDAG_POSTGRES_DATABASE="${SNOWDAG_POSTGRES_DATABASE:-airflow_metadata}"
SNOWDAG_POSTGRES_USER="${SNOWDAG_POSTGRES_USER:-airflow_metadata}"
SNOWDAG_POSTGRES_PASSWORD="${SNOWDAG_POSTGRES_PASSWORD:-}"
SNOWDAG_POSTGRES_PASSWORD_FILE="${SNOWDAG_POSTGRES_PASSWORD_FILE:-}"
SNOWDAG_POSTGRES_SSLMODE="${SNOWDAG_POSTGRES_SSLMODE:-require}"
SNOWDAG_POSTGRES_SSLROOTCERT="${SNOWDAG_POSTGRES_SSLROOTCERT:-}"
SNOWDAG_POSTGRES_NETWORK_RULE_TYPE="${SNOWDAG_POSTGRES_NETWORK_RULE_TYPE:-HOST_PORT}"
SNOWDAG_POSTGRES_USE_EAI="${SNOWDAG_POSTGRES_USE_EAI:-true}"
SNOWDAG_DIAGNOSTIC_NO_EAI="${SNOWDAG_DIAGNOSTIC_NO_EAI:-false}"
SNOWDAG_POSTGRES_NETWORK_POLICY="${SNOWDAG_POSTGRES_NETWORK_POLICY:-SNOWDAG_AIRFLOW_METADATA_POLICY}"
SNOWDAG_POSTGRES_MANAGED_BY_SNOWDAG="${SNOWDAG_POSTGRES_MANAGED_BY_SNOWDAG:-false}"
SNOWDAG_AIRFLOW_METADATA_EAI="${SNOWDAG_AIRFLOW_METADATA_EAI:-SNOWDAG_AIRFLOW_METADATA_EAI}"
SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE="${SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE:-SNOWDAG_AIRFLOW_METADATA_EGRESS}"

require_snowflake_connection() {
  if [[ -z "$SNOWFLAKE_CONNECTION" || "$SNOWFLAKE_CONNECTION" == "your-snowflake-cli-connection" ]]; then
    echo "Set SNOWFLAKE_CONNECTION in .env to a Snowflake CLI connection name." >&2
    exit 1
  fi
}

snow_sql() {
  require_snowflake_connection
  /bin/zsh -lc 'snow sql -c "$1" "${@:2}"' -- "$SNOWFLAKE_CONNECTION" "$@"
}

snow_sql_csv() {
  require_snowflake_connection
  /bin/zsh -lc 'snow sql -c "$1" --format CSV "${@:2}"' -- "$SNOWFLAKE_CONNECTION" "$@"
}

repository_url() {
  snow_sql_csv -f sql/10_show_repository_url.sql \
    | awk -F, '
      NR == 1 {
        for (i = 1; i <= NF; i++) {
          gsub(/"/, "", $i)
          if (tolower($i) == "repository_url") {
            col = i
          }
        }
      }
      NR > 1 && col {
        value = $col
        gsub(/"/, "", value)
        if (value ~ /registry\.snowflakecomputing\.com/) {
          print value
          exit
        }
      }
    '
}

image_url() {
  local repo_url
  repo_url="$(repository_url)"
  if [[ -z "$repo_url" ]]; then
    echo "Could not resolve Snowflake image repository URL. Run ./scripts/bootstrap.sh first." >&2
    exit 1
  fi
  printf "%s/%s:%s\n" "$repo_url" "$SNOWDAG_IMAGE_NAME" "$SNOWDAG_IMAGE_TAG"
}
