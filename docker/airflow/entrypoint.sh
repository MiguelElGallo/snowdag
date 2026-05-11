#!/usr/bin/env bash
set -euo pipefail

export AIRFLOW_ADMIN_USERNAME="${AIRFLOW_ADMIN_USERNAME:-snowdag}"
export AIRFLOW_ADMIN_EMAIL="${AIRFLOW_ADMIN_EMAIL:-snowdag@example.com}"
export AIRFLOW_ADMIN_PASSWORD="${AIRFLOW_ADMIN_PASSWORD:?AIRFLOW_ADMIN_PASSWORD must be set by the service spec.}"
export AIRFLOW__WEBSERVER__SECRET_KEY="${AIRFLOW__WEBSERVER__SECRET_KEY:?AIRFLOW__WEBSERVER__SECRET_KEY must be set by the service spec.}"

airflow db migrate

airflow users create \
  --username "$AIRFLOW_ADMIN_USERNAME" \
  --password "$AIRFLOW_ADMIN_PASSWORD" \
  --firstname Snow \
  --lastname DAG \
  --role Admin \
  --email "$AIRFLOW_ADMIN_EMAIL" >/tmp/snowdag-airflow-user.log 2>&1 || true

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
