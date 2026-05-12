#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

if [[ "$SNOWDAG_POSTGRES_USE_EAI" == "false" && "$SNOWDAG_DIAGNOSTIC_NO_EAI" == "true" ]]; then
  echo "Diagnostic no-EAI mode is not a release verification path for Snowflake Postgres metadata." >&2
  exit 1
fi

snow_sql -q "SELECT CURRENT_ACCOUNT(), CURRENT_USER(), CURRENT_ROLE(), CURRENT_VERSION()"

attempts="${SNOWDAG_VERIFY_ATTEMPTS:-60}"
sleep_seconds="${SNOWDAG_VERIFY_SLEEP_SECONDS:-20}"
log_file="$SNOWDAG_WORK_DIR/verify.log"
airflow_log_file="$SNOWDAG_WORK_DIR/airflow-startup.log"

verify_airflow_metadata_logs() {
  if ! snow spcs service logs "${SNOWDAG_DATABASE}.SERVICES.AIRFLOW" \
    --container-name airflow \
    --instance-id 0 \
    --num-lines 1000 \
    --role "$SNOWDAG_SERVICE_ROLE" \
    -c "$SNOWFLAKE_CONNECTION" >"$airflow_log_file" 2>&1; then
    cat "$airflow_log_file" >&2
    return 1
  fi

  if grep -Eqi 'sqlite|SequentialExecutor' "$airflow_log_file"; then
    echo "Airflow logs still mention SQLite or SequentialExecutor. Metadata posture is not acceptable." >&2
    tail -80 "$airflow_log_file" >&2
    return 1
  fi

  if ! grep -q "Airflow metadata database: PostgreSQL" "$airflow_log_file"; then
    echo "Airflow logs do not prove PostgreSQL metadata startup." >&2
    tail -80 "$airflow_log_file" >&2
    return 1
  fi
}

for attempt in $(seq 1 "$attempts"); do
  if snow_sql -f sql/20_verify.sql >"$log_file" 2>&1; then
    verify_airflow_metadata_logs
    cat "$log_file"
    exit 0
  fi

  echo "Verification attempt $attempt/$attempts did not pass yet."
  tail -40 "$log_file" || true

  if [[ "$attempt" -lt "$attempts" ]]; then
    sleep "$sleep_seconds"
  fi
done

echo "Verification did not pass after $attempts attempts." >&2
exit 1
