#!/usr/bin/env bash
set -euo pipefail

read_file_env() {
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

  export "$name=$value"
}

build_postgres_sqlalchemy_uri() {
  python - <<'PY'
import os
import sys
from urllib.parse import quote, urlencode

required = [
    "SNOWDAG_POSTGRES_HOST",
    "SNOWDAG_POSTGRES_PORT",
    "SNOWDAG_POSTGRES_DATABASE",
    "SNOWDAG_POSTGRES_USER",
    "SNOWDAG_POSTGRES_PASSWORD",
]
missing = [name for name in required if not os.environ.get(name)]
if missing:
    print(f"Missing metadata database settings: {', '.join(missing)}", file=sys.stderr)
    sys.exit(1)

sslmode = os.environ.get("SNOWDAG_POSTGRES_SSLMODE", "verify-full")
params = {"sslmode": sslmode}
sslrootcert = os.environ.get("SNOWDAG_POSTGRES_SSLROOTCERT", "").strip()
if sslrootcert:
    params["sslrootcert"] = sslrootcert

user = quote(os.environ["SNOWDAG_POSTGRES_USER"], safe="")
password = quote(os.environ["SNOWDAG_POSTGRES_PASSWORD"], safe="")
host = os.environ["SNOWDAG_POSTGRES_HOST"].strip()
port = os.environ["SNOWDAG_POSTGRES_PORT"].strip()
database = quote(os.environ["SNOWDAG_POSTGRES_DATABASE"], safe="")

print(f"postgresql+psycopg2://{user}:{password}@{host}:{port}/{database}?{urlencode(params)}")
PY
}

read_file_env AIRFLOW_ADMIN_USERNAME
read_file_env AIRFLOW_ADMIN_PASSWORD
read_file_env AIRFLOW_ADMIN_EMAIL
read_file_env AIRFLOW__WEBSERVER__SECRET_KEY
read_file_env AIRFLOW__CORE__FERNET_KEY
read_file_env AIRFLOW__DATABASE__SQL_ALCHEMY_CONN
read_file_env SNOWDAG_POSTGRES_PASSWORD

export AIRFLOW_ADMIN_USERNAME="${AIRFLOW_ADMIN_USERNAME:-snowdag}"
export AIRFLOW_ADMIN_EMAIL="${AIRFLOW_ADMIN_EMAIL:-snowdag@example.com}"
export AIRFLOW_ADMIN_PASSWORD="${AIRFLOW_ADMIN_PASSWORD:?AIRFLOW_ADMIN_PASSWORD must be set by a Snowflake secret or file.}"
export AIRFLOW__WEBSERVER__SECRET_KEY="${AIRFLOW__WEBSERVER__SECRET_KEY:?AIRFLOW__WEBSERVER__SECRET_KEY must be set by a Snowflake secret or file.}"
export AIRFLOW__CORE__FERNET_KEY="${AIRFLOW__CORE__FERNET_KEY:?AIRFLOW__CORE__FERNET_KEY must be set by a Snowflake secret or file.}"

if [[ -z "${AIRFLOW__DATABASE__SQL_ALCHEMY_CONN:-}" ]]; then
  AIRFLOW__DATABASE__SQL_ALCHEMY_CONN="$(build_postgres_sqlalchemy_uri)"
  export AIRFLOW__DATABASE__SQL_ALCHEMY_CONN
fi

case "$AIRFLOW__DATABASE__SQL_ALCHEMY_CONN" in
  sqlite:*)
    echo "Refusing to start: Airflow metadata is configured for SQLite." >&2
    exit 1
    ;;
  postgresql+psycopg2://*|postgresql://*)
    ;;
  *)
    echo "Refusing to start: Airflow metadata must use PostgreSQL, preferably postgresql+psycopg2://." >&2
    exit 1
    ;;
esac

echo "Airflow metadata database: PostgreSQL via ${SNOWDAG_POSTGRES_HOST:-configured SQLAlchemy URL}."

airflow db migrate
airflow db check

if airflow users create \
  --username "$AIRFLOW_ADMIN_USERNAME" \
  --password "$AIRFLOW_ADMIN_PASSWORD" \
  --firstname Snow \
  --lastname DAG \
  --role Admin \
  --email "$AIRFLOW_ADMIN_EMAIL" >/tmp/snowdag-airflow-user.log 2>&1; then
  echo "Created Airflow admin user $AIRFLOW_ADMIN_USERNAME."
elif grep -qi "already exist" /tmp/snowdag-airflow-user.log; then
  echo "Airflow admin user $AIRFLOW_ADMIN_USERNAME already exists."
else
  cat /tmp/snowdag-airflow-user.log >&2
  exit 1
fi

airflow scheduler &

if [[ "${SNOWDAG_TRIGGER_ON_START:-true}" == "true" ]]; then
  (
    sleep "${SNOWDAG_TRIGGER_DELAY_SECONDS:-30}"
    for attempt in $(seq 1 "${SNOWDAG_TRIGGER_ATTEMPTS:-30}"); do
      if airflow dags unpause snowdag_dbt_snowpark && airflow dags trigger snowdag_dbt_snowpark; then
        exit 0
      fi
      echo "DAG trigger attempt ${attempt} failed; retrying." >&2
      sleep "${SNOWDAG_TRIGGER_RETRY_SECONDS:-5}"
    done
    echo "Unable to trigger snowdag_dbt_snowpark after ${SNOWDAG_TRIGGER_ATTEMPTS:-30} attempts." >&2
  ) &
fi

exec airflow webserver --port "${PORT:-8080}"
