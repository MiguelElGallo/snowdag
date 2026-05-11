#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

mode="${1:-}"
credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env"
credentials_display=".snowdag/airflow_credentials.env"

require_python() {
  if ! command -v python3 >/dev/null 2>&1; then
    echo "Install python3 so this script can parse Snowflake CSV output." >&2
    exit 1
  fi
}

csv_service_names() {
  python3 -c '
import csv
import sys

reader = csv.DictReader(sys.stdin)
for row in reader:
    fields = {key.lower(): value for key, value in row.items() if key}
    name = fields.get("name")
    if name:
        print(name)
'
}

csv_endpoint_rows() {
  local service_name="$1"

  SERVICE_NAME="$service_name" python3 -c '
import csv
import os
import sys

service_name = os.environ["SERVICE_NAME"]
reader = csv.DictReader(sys.stdin)

for row in reader:
    fields = {key.lower(): value for key, value in row.items() if key}
    endpoint_name = fields.get("name", "")
    is_public = fields.get("is_public", "")
    ingress_url = fields.get("ingress_url", "")
    private_url = fields.get("privatelink_ingress_url", "")
    port = fields.get("port", "")

    if ingress_url and (" " in ingress_url or ingress_url.lower().startswith("endpoints provisioning")):
        ingress_url = ""
    elif ingress_url and not ingress_url.startswith(("http://", "https://")):
        ingress_url = f"https://{ingress_url}"

    print("\t".join([service_name, endpoint_name, is_public, port, ingress_url, private_url]))
'
}

service_names() {
  snow_sql_csv --role "$SNOWDAG_SERVICE_ROLE" -q "SHOW SERVICES IN SCHEMA ${SNOWDAG_DATABASE}.SERVICES" | csv_service_names
}

endpoint_rows() {
  local service_name="$1"

  snow_sql_csv --role "$SNOWDAG_SERVICE_ROLE" -q "SHOW ENDPOINTS IN SERVICE ${SNOWDAG_DATABASE}.SERVICES.${service_name}" |
    csv_endpoint_rows "$service_name"
}

upper() {
  printf "%s" "$1" | tr '[:lower:]' '[:upper:]'
}

print_airflow_credentials() {
  if [[ ! -f "$credentials_file" ]]; then
    echo
    echo "Airflow credentials: not found"
    echo "Run make deploy first. The deploy script writes $credentials_display."
    return
  fi

  (
    # shellcheck disable=SC1090
    source "$credentials_file"
    echo
    echo "Airflow login"
    echo "  Username: ${AIRFLOW_ADMIN_USERNAME}"
    echo "  Password file: $credentials_display"
    echo "  Show password: source $credentials_display && printf '%s\\n' \"\$AIRFLOW_ADMIN_PASSWORD\""
  )
}

require_python

airflow_url=""
found_services=0

while IFS= read -r service; do
  found_services=1
  while IFS=$'\t' read -r service_name endpoint_name is_public port ingress_url private_url; do
    service_name_upper="$(upper "$service_name")"
    endpoint_name_upper="$(upper "$endpoint_name")"
    is_public_upper="$(upper "$is_public")"

    if [[ "$mode" == "--airflow-url" && "$service_name_upper" == "AIRFLOW" && "$endpoint_name_upper" == "AIRFLOW" && "$is_public_upper" == "TRUE" && -n "$ingress_url" ]]; then
      printf "%s\n" "$ingress_url"
      exit 0
    fi

    if [[ "$service_name_upper" == "AIRFLOW" && "$endpoint_name_upper" == "AIRFLOW" && "$is_public_upper" == "TRUE" && -n "$ingress_url" ]]; then
      airflow_url="$ingress_url"
    fi

    if [[ "$mode" != "--airflow-url" && "$is_public_upper" == "TRUE" ]]; then
      echo "Service:  $service_name"
      echo "Endpoint: $endpoint_name"
      echo "Public:   $is_public"
      echo "Port:     $port"
      if [[ -n "$ingress_url" ]]; then
        echo "URL:      $ingress_url"
      else
        echo "URL:      unavailable"
      fi
      echo
    fi
  done < <(endpoint_rows "$service")
done < <(service_names)

if [[ "$found_services" -eq 0 ]]; then
  if [[ "$mode" == "--airflow-url" ]]; then
    echo "No services found in ${SNOWDAG_DATABASE}.SERVICES." >&2
    exit 1
  fi

  echo "No services found in ${SNOWDAG_DATABASE}.SERVICES."
  exit 0
fi

if [[ "$mode" == "--airflow-url" ]]; then
  echo "Could not find a public Airflow endpoint URL." >&2
  exit 1
fi

if [[ -n "$airflow_url" ]]; then
  echo "Open Airflow: $airflow_url"
fi

print_airflow_credentials
