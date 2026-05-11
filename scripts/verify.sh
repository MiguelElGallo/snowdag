#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

snow_sql -q "SELECT CURRENT_ACCOUNT(), CURRENT_USER(), CURRENT_ROLE(), CURRENT_VERSION()"

attempts="${SNOWDAG_VERIFY_ATTEMPTS:-60}"
sleep_seconds="${SNOWDAG_VERIFY_SLEEP_SECONDS:-20}"
log_file="$SNOWDAG_WORK_DIR/verify.log"

for attempt in $(seq 1 "$attempts"); do
  if snow_sql -f sql/20_verify.sql >"$log_file" 2>&1; then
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
