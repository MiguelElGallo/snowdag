#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

SNOWDAG_POSTGRES_COMPUTE_FAMILY="${SNOWDAG_POSTGRES_COMPUTE_FAMILY:-BURST_S}"
SNOWDAG_POSTGRES_STORAGE_GB="${SNOWDAG_POSTGRES_STORAGE_GB:-10}"
SNOWDAG_POSTGRES_VERSION="${SNOWDAG_POSTGRES_VERSION:-16}"
SNOWDAG_POSTGRES_CONNECTIVITY="${SNOWDAG_POSTGRES_CONNECTIVITY:-privatelink}"
SNOWDAG_POSTGRES_NETWORK_POLICY="${SNOWDAG_POSTGRES_NETWORK_POLICY:-SNOWDAG_AIRFLOW_METADATA_POLICY}"
SNOWDAG_POSTGRES_INGRESS_RULE="${SNOWDAG_POSTGRES_INGRESS_RULE:-SNOWDAG_AIRFLOW_METADATA_INGRESS}"
SNOWDAG_POSTGRES_INGRESS_CIDRS="${SNOWDAG_POSTGRES_INGRESS_CIDRS:-}"
SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS="${SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS:-false}"
SNOWDAG_POSTGRES_ADMIN_USER="${SNOWDAG_POSTGRES_ADMIN_USER:-snowflake_admin}"
SNOWDAG_POSTGRES_ADMIN_PASSWORD="${SNOWDAG_POSTGRES_ADMIN_PASSWORD:-}"
SNOWDAG_POSTGRES_ADMIN_PASSWORD_FILE="${SNOWDAG_POSTGRES_ADMIN_PASSWORD_FILE:-}"

create_sql="$SNOWDAG_WORK_DIR/create_postgres_instance.sql"
create_output="$SNOWDAG_WORK_DIR/postgres_instance_create.json"
airflow_env="$SNOWDAG_WORK_DIR/postgres_airflow.env"
airflow_password_file="$SNOWDAG_WORK_DIR/postgres_airflow_password"
snowdag_managed_postgres="${SNOWDAG_POSTGRES_MANAGED_BY_SNOWDAG:-false}"

sql_literal() {
  local value="$1"
  printf "'%s'" "${value//\'/\'\'}"
}

shell_assignment() {
  printf "%s=%q\n" "$1" "$2"
}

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

  echo "Install python3 or openssl so bootstrap can generate a Postgres password." >&2
  exit 1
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

validate_identifier() {
  local name="$1"
  local value="$2"

  if [[ ! "$value" =~ ^[A-Za-z_][A-Za-z0-9_$]*$ ]]; then
    echo "$name must be an unquoted Snowflake identifier. Got: $value" >&2
    exit 1
  fi
}

network_rule_value_list() {
  local values=()
  local cidr
  local remaining="$SNOWDAG_POSTGRES_INGRESS_CIDRS,"

  while [[ "$remaining" == *,* ]]; do
    cidr="${remaining%%,*}"
    remaining="${remaining#*,}"
    cidr="${cidr//[[:space:]]/}"
    [[ -n "$cidr" ]] || continue
    if [[ "$cidr" == "0.0.0.0/0" && "$SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS" != "true" ]]; then
      echo "Refusing SNOWDAG_POSTGRES_INGRESS_CIDRS=0.0.0.0/0. Use a restrictive CIDR or explicitly set SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS=true for a temporary lab." >&2
      exit 1
    fi
    values+=("$(sql_literal "$cidr")")
  done

  if [[ "${#values[@]}" -eq 0 ]]; then
    echo "SNOWDAG_POSTGRES_INGRESS_CIDRS is required to create a managed Snowflake Postgres instance safely." >&2
    echo "Use the SPCS egress CIDR or a private connectivity CIDR. Open lab ingress requires SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS=true." >&2
    exit 1
  fi

  local IFS=,
  printf "%s" "${values[*]}"
}

apply_public_network_policy() {
  local value_list
  local policy_comment="Postgres ingress for SnowDAG Airflow metadata."
  local rule_name="${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_NETWORKING_SCHEMA}.${SNOWDAG_POSTGRES_INGRESS_RULE}"

  value_list="$(network_rule_value_list)"
  if [[ "$SNOWDAG_POSTGRES_INGRESS_CIDRS" == *"0.0.0.0/0"* ]]; then
    policy_comment="Open lab ingress for SnowDAG Airflow metadata. Do not use for production."
  fi

  snow_sql -q "
USE ROLE ACCOUNTADMIN;
CREATE NETWORK RULE IF NOT EXISTS ${rule_name}
  TYPE = IPV4
  VALUE_LIST = (${value_list})
  MODE = POSTGRES_INGRESS;
ALTER NETWORK RULE ${rule_name}
  SET VALUE_LIST = (${value_list});
CREATE NETWORK POLICY IF NOT EXISTS ${SNOWDAG_POSTGRES_NETWORK_POLICY}
  ALLOWED_NETWORK_RULE_LIST = ('${rule_name}')
  COMMENT = $(sql_literal "$policy_comment");
ALTER NETWORK POLICY ${SNOWDAG_POSTGRES_NETWORK_POLICY}
  SET ALLOWED_NETWORK_RULE_LIST = ('${rule_name}')
      COMMENT = $(sql_literal "$policy_comment");
ALTER POSTGRES INSTANCE ${SNOWDAG_POSTGRES_INSTANCE}
  SET NETWORK_POLICY = $(sql_literal "$SNOWDAG_POSTGRES_NETWORK_POLICY");
"
}

postgres_instance_exists() {
  local like_value
  like_value="$(sql_literal "$SNOWDAG_POSTGRES_INSTANCE")"
  snow_sql --format JSON -q "SHOW POSTGRES INSTANCES LIKE ${like_value};" |
    python3 -c 'import json,sys; sys.exit(0 if json.load(sys.stdin) else 1)'
}

extract_create_credentials() {
  python3 - "$create_output" <<'PY'
import json
import os
import sys

path = sys.argv[1]
try:
    rows = json.load(open(path, encoding="utf-8"))
except Exception:
    sys.exit(0)

if not rows:
    sys.exit(0)

row = rows[0]
host = row.get("host") or row.get("HOST") or ""
access_roles = row.get("access_roles") or row.get("ACCESS_ROLES") or {}

if isinstance(access_roles, str):
    try:
        access_roles = json.loads(access_roles)
    except Exception:
        access_roles = {}

def find_password(obj, role_name):
    if isinstance(obj, dict):
        for key, value in obj.items():
            if str(key).lower() == role_name:
                if isinstance(value, dict):
                    password = value.get("password") or value.get("PASSWORD")
                    username = value.get("username") or value.get("USER") or role_name
                    if password:
                        return username, password
                if isinstance(value, str):
                    return role_name, value
        for value in obj.values():
            found = find_password(value, role_name)
            if found:
                return found
    if isinstance(obj, list):
        for value in obj:
            found = find_password(value, role_name)
            if found:
                return found
    return None

admin = find_password(access_roles, "snowflake_admin")
application = find_password(access_roles, "application")
if host:
    print(f"SNOWDAG_POSTGRES_HOST={host}")
if admin:
    print(f"SNOWDAG_POSTGRES_ADMIN_USER={admin[0]}")
    print(f"SNOWDAG_POSTGRES_ADMIN_PASSWORD={admin[1]}")
if application:
    print(f"SNOWDAG_POSTGRES_APP_USER={application[0]}")
    print(f"SNOWDAG_POSTGRES_APP_PASSWORD={application[1]}")
PY
}

describe_postgres_property() {
  local property="$1"
  snow_sql --format JSON -q "DESCRIBE POSTGRES INSTANCE ${SNOWDAG_POSTGRES_INSTANCE};" |
    PROPERTY="$property" python3 -c '
import json
import os
import sys

rows = json.load(sys.stdin)
prop = os.environ["PROPERTY"]
for row in rows:
    if row.get("property") == prop:
        print(row.get("value") or "")
        break
'
}

wait_for_postgres_state() {
  local expected="$1"
  local attempts="${SNOWDAG_POSTGRES_WAIT_ATTEMPTS:-80}"
  local sleep_seconds="${SNOWDAG_POSTGRES_WAIT_SECONDS:-15}"
  local state

  for attempt in $(seq 1 "$attempts"); do
    state="$(describe_postgres_property state)"
    echo "Postgres instance state: ${state:-unknown} (${attempt}/${attempts})"
    [[ "$state" == "$expected" ]] && return 0
    sleep "$sleep_seconds"
  done

  echo "Postgres instance did not reach ${expected}." >&2
  return 1
}

show_privatelink_connection_id() {
  snow_sql --format JSON -q "SHOW PRIVATELINK CONNECTIONS IN POSTGRES INSTANCE ${SNOWDAG_POSTGRES_INSTANCE};" |
    python3 -c '
import json
import sys

rows = json.load(sys.stdin)
for row in rows:
    fields = {str(k).lower(): v for k, v in row.items()}
    status = str(fields.get("status", "")).upper()
    connection_id = fields.get("connection_id") or fields.get("id") or fields.get("name")
    if connection_id and status in {"PENDING", "APPROVED"}:
        print(connection_id)
        break
'
}

ensure_privatelink() {
  local host="$1"
  local service_identifier
  local connection_id

  wait_for_postgres_state READY
  service_identifier="$(describe_postgres_property privatelink_service_identifier)"

  if [[ -z "$service_identifier" ]]; then
    snow_sql -q "ALTER POSTGRES INSTANCE ${SNOWDAG_POSTGRES_INSTANCE} ENABLE PRIVATELINK;"
  fi

  for _ in $(seq 1 "${SNOWDAG_POSTGRES_PRIVATELINK_WAIT_ATTEMPTS:-80}"); do
    service_identifier="$(describe_postgres_property privatelink_service_identifier)"
    [[ -n "$service_identifier" ]] && break
    echo "Waiting for Snowflake Postgres Private Link service identifier."
    sleep "${SNOWDAG_POSTGRES_PRIVATELINK_WAIT_SECONDS:-15}"
  done

  if [[ -z "$service_identifier" ]]; then
    echo "Private Link service identifier was not populated." >&2
    exit 1
  fi

  snow_sql -q "SELECT SYSTEM\$PROVISION_PRIVATELINK_ENDPOINT($(sql_literal "$service_identifier"), $(sql_literal "$host"));"
  connection_id="$(show_privatelink_connection_id)"

  if [[ -z "$connection_id" ]]; then
    echo "Could not find a pending or approved Private Link connection for ${SNOWDAG_POSTGRES_INSTANCE}." >&2
    exit 1
  fi

  snow_sql -q "ALTER POSTGRES INSTANCE ${SNOWDAG_POSTGRES_INSTANCE} AUTHORIZE PRIVATELINK CONNECTIONS = ($(sql_literal "$connection_id"));"
}

bootstrap_airflow_database() {
  local admin_password="$1"
  local postgres_ssl_query="sslmode=${SNOWDAG_POSTGRES_SSLMODE}"

  if [[ -z "$SNOWDAG_POSTGRES_HOST" || -z "$admin_password" ]]; then
    echo "Snowflake Postgres instance output was saved to $create_output."
    echo "Set SNOWDAG_POSTGRES_HOST and SNOWDAG_POSTGRES_ADMIN_PASSWORD, then rerun make postgres-bootstrap to create the Airflow database/user."
    return
  fi

  if ! command -v psql >/dev/null 2>&1; then
    echo "psql is required to create the Airflow database/user inside Snowflake Postgres." >&2
    exit 1
  fi

  if [[ -z "$SNOWDAG_POSTGRES_PASSWORD" ]]; then
    SNOWDAG_POSTGRES_PASSWORD="$(generate_secret)"
    printf "%s" "$SNOWDAG_POSTGRES_PASSWORD" > "$airflow_password_file"
    chmod 600 "$airflow_password_file"
  fi

  if [[ -n "$SNOWDAG_POSTGRES_SSLROOTCERT" ]]; then
    postgres_ssl_query="${postgres_ssl_query}&sslrootcert=${SNOWDAG_POSTGRES_SSLROOTCERT}"
  fi

  PGPASSWORD="$admin_password" psql \
    "postgresql://${SNOWDAG_POSTGRES_ADMIN_USER}@${SNOWDAG_POSTGRES_HOST}:${SNOWDAG_POSTGRES_PORT}/postgres?${postgres_ssl_query}" \
    --set=ON_ERROR_STOP=1 \
    --set=airflow_db="$SNOWDAG_POSTGRES_DATABASE" \
    --set=airflow_user="$SNOWDAG_POSTGRES_USER" \
    --set=airflow_password="$SNOWDAG_POSTGRES_PASSWORD" <<'SQL'
SELECT format('CREATE USER %I', :'airflow_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = :'airflow_user')\gexec

ALTER USER :"airflow_user" WITH PASSWORD :'airflow_password';

SELECT format('CREATE DATABASE %I OWNER %I', :'airflow_db', :'airflow_user')
WHERE NOT EXISTS (SELECT 1 FROM pg_database WHERE datname = :'airflow_db')\gexec

GRANT ALL PRIVILEGES ON DATABASE :"airflow_db" TO :"airflow_user";
\connect :"airflow_db"
GRANT ALL ON SCHEMA public TO :"airflow_user";
SQL

  {
    shell_assignment SNOWDAG_POSTGRES_HOST "$SNOWDAG_POSTGRES_HOST"
    shell_assignment SNOWDAG_POSTGRES_PORT "$SNOWDAG_POSTGRES_PORT"
    shell_assignment SNOWDAG_POSTGRES_DATABASE "$SNOWDAG_POSTGRES_DATABASE"
    shell_assignment SNOWDAG_POSTGRES_USER "$SNOWDAG_POSTGRES_USER"
    shell_assignment SNOWDAG_POSTGRES_PASSWORD_FILE "$airflow_password_file"
    shell_assignment SNOWDAG_POSTGRES_SSLMODE "$SNOWDAG_POSTGRES_SSLMODE"
    shell_assignment SNOWDAG_POSTGRES_SSLROOTCERT "$SNOWDAG_POSTGRES_SSLROOTCERT"
    shell_assignment SNOWDAG_POSTGRES_MANAGED_BY_SNOWDAG "$snowdag_managed_postgres"
  } > "$airflow_env"
  chmod 600 "$airflow_env"

  echo "Airflow metadata database/user are ready."
  echo "SnowDAG metadata env: .snowdag/postgres_airflow.env"
}

validate_identifier SNOWDAG_POSTGRES_INSTANCE "$SNOWDAG_POSTGRES_INSTANCE"
if [[ "$SNOWDAG_POSTGRES_CONNECTIVITY" != "privatelink" && "$SNOWDAG_POSTGRES_CONNECTIVITY" != "public_cidr" ]]; then
  echo "SNOWDAG_POSTGRES_CONNECTIVITY must be privatelink or public_cidr." >&2
  exit 1
fi
validate_identifier SNOWDAG_POSTGRES_NETWORK_POLICY "$SNOWDAG_POSTGRES_NETWORK_POLICY"
validate_identifier SNOWDAG_POSTGRES_INGRESS_RULE "$SNOWDAG_POSTGRES_INGRESS_RULE"
validate_identifier SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE "$SNOWDAG_AIRFLOW_METADATA_EGRESS_RULE"
validate_identifier SNOWDAG_AIRFLOW_METADATA_EAI "$SNOWDAG_AIRFLOW_METADATA_EAI"

SNOWDAG_POSTGRES_ADMIN_PASSWORD="$(read_secret_value SNOWDAG_POSTGRES_ADMIN_PASSWORD)"
SNOWDAG_POSTGRES_PASSWORD="$(read_secret_value SNOWDAG_POSTGRES_PASSWORD)"

instance_already_exists=false
if postgres_instance_exists; then
  instance_already_exists=true
elif [[ "$SNOWDAG_POSTGRES_CONNECTIVITY" == "public_cidr" && -z "$SNOWDAG_POSTGRES_INGRESS_CIDRS" ]]; then
  network_rule_value_list >/dev/null
fi

snow_sql -f sql/00_bootstrap.sql

if [[ "$instance_already_exists" == "true" ]]; then
  echo "Snowflake Postgres instance ${SNOWDAG_POSTGRES_INSTANCE} already exists."
  if [[ -f "$create_output" ]]; then
    while IFS='=' read -r key value; do
      case "$key" in
        SNOWDAG_POSTGRES_HOST) SNOWDAG_POSTGRES_HOST="$value" ;;
        SNOWDAG_POSTGRES_ADMIN_USER) SNOWDAG_POSTGRES_ADMIN_USER="$value" ;;
        SNOWDAG_POSTGRES_ADMIN_PASSWORD) SNOWDAG_POSTGRES_ADMIN_PASSWORD="$value" ;;
        SNOWDAG_POSTGRES_APP_USER) SNOWDAG_POSTGRES_APP_USER="$value" ;;
        SNOWDAG_POSTGRES_APP_PASSWORD) SNOWDAG_POSTGRES_APP_PASSWORD="$value" ;;
      esac
    done < <(extract_create_credentials)
  fi
  if [[ "$SNOWDAG_POSTGRES_CONNECTIVITY" == "public_cidr" ]]; then
    apply_public_network_policy
  fi
else
  snowdag_managed_postgres=true
  if [[ "$SNOWDAG_POSTGRES_CONNECTIVITY" == "public_cidr" ]]; then
    value_list="$(network_rule_value_list)"
    network_policy_sql="NETWORK_POLICY = $(sql_literal "$SNOWDAG_POSTGRES_NETWORK_POLICY")"
    policy_comment="Restrictive ingress for SnowDAG Airflow metadata Postgres."
    if [[ "$SNOWDAG_POSTGRES_INGRESS_CIDRS" == *"0.0.0.0/0"* ]]; then
      policy_comment="Open lab ingress for SnowDAG Airflow metadata. Do not use for production."
    fi
  else
    value_list=""
    network_policy_sql=""
    policy_comment=""
  fi
  {
    echo "USE ROLE ACCOUNTADMIN;"
    if [[ "$SNOWDAG_POSTGRES_CONNECTIVITY" == "public_cidr" ]]; then
      echo "CREATE OR REPLACE NETWORK RULE ${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_NETWORKING_SCHEMA}.${SNOWDAG_POSTGRES_INGRESS_RULE}"
      echo "  TYPE = IPV4"
      echo "  VALUE_LIST = (${value_list})"
      echo "  MODE = POSTGRES_INGRESS;"
      echo "CREATE OR REPLACE NETWORK POLICY ${SNOWDAG_POSTGRES_NETWORK_POLICY}"
      echo "  ALLOWED_NETWORK_RULE_LIST = ('${SNOWDAG_SECURITY_DATABASE}.${SNOWDAG_SECURITY_NETWORKING_SCHEMA}.${SNOWDAG_POSTGRES_INGRESS_RULE}')"
      echo "  COMMENT = $(sql_literal "$policy_comment");"
    fi
    echo "CREATE POSTGRES INSTANCE ${SNOWDAG_POSTGRES_INSTANCE}"
    echo "  COMPUTE_FAMILY = $(sql_literal "$SNOWDAG_POSTGRES_COMPUTE_FAMILY")"
    echo "  STORAGE_SIZE_GB = ${SNOWDAG_POSTGRES_STORAGE_GB}"
    echo "  AUTHENTICATION_AUTHORITY = POSTGRES"
    echo "  POSTGRES_VERSION = ${SNOWDAG_POSTGRES_VERSION}"
    [[ -n "$network_policy_sql" ]] && echo "  ${network_policy_sql}"
    echo "  HIGH_AVAILABILITY = FALSE"
    echo "  COMMENT = 'Airflow metadata database for SnowDAG.';"
  } > "$create_sql"

  snow_sql --format JSON -f "$create_sql" > "$create_output"
  chmod 600 "$create_output"

  while IFS='=' read -r key value; do
    case "$key" in
      SNOWDAG_POSTGRES_HOST) SNOWDAG_POSTGRES_HOST="$value" ;;
      SNOWDAG_POSTGRES_ADMIN_USER) SNOWDAG_POSTGRES_ADMIN_USER="$value" ;;
      SNOWDAG_POSTGRES_ADMIN_PASSWORD) SNOWDAG_POSTGRES_ADMIN_PASSWORD="$value" ;;
      SNOWDAG_POSTGRES_APP_USER) SNOWDAG_POSTGRES_APP_USER="$value" ;;
      SNOWDAG_POSTGRES_APP_PASSWORD) SNOWDAG_POSTGRES_APP_PASSWORD="$value" ;;
    esac
  done < <(extract_create_credentials)
fi

if [[ -z "$SNOWDAG_POSTGRES_HOST" ]]; then
  SNOWDAG_POSTGRES_HOST="$(describe_postgres_property host)"
fi

if [[ "$SNOWDAG_POSTGRES_CONNECTIVITY" == "privatelink" ]]; then
  ensure_privatelink "$SNOWDAG_POSTGRES_HOST"
  if [[ -z "${SNOWDAG_POSTGRES_PASSWORD:-}" && -n "${SNOWDAG_POSTGRES_APP_PASSWORD:-}" ]]; then
    SNOWDAG_POSTGRES_USER="${SNOWDAG_POSTGRES_APP_USER:-application}"
    SNOWDAG_POSTGRES_PASSWORD="$SNOWDAG_POSTGRES_APP_PASSWORD"
    SNOWDAG_POSTGRES_DATABASE="postgres"
    printf "%s" "$SNOWDAG_POSTGRES_PASSWORD" > "$airflow_password_file"
    chmod 600 "$airflow_password_file"
    {
      shell_assignment SNOWDAG_POSTGRES_HOST "$SNOWDAG_POSTGRES_HOST"
      shell_assignment SNOWDAG_POSTGRES_PORT "$SNOWDAG_POSTGRES_PORT"
      shell_assignment SNOWDAG_POSTGRES_DATABASE "$SNOWDAG_POSTGRES_DATABASE"
      shell_assignment SNOWDAG_POSTGRES_USER "$SNOWDAG_POSTGRES_USER"
      shell_assignment SNOWDAG_POSTGRES_PASSWORD_FILE "$airflow_password_file"
      shell_assignment SNOWDAG_POSTGRES_SSLMODE "$SNOWDAG_POSTGRES_SSLMODE"
      shell_assignment SNOWDAG_POSTGRES_SSLROOTCERT "$SNOWDAG_POSTGRES_SSLROOTCERT"
      shell_assignment SNOWDAG_POSTGRES_NETWORK_RULE_TYPE "PRIVATE_HOST_PORT"
      shell_assignment SNOWDAG_POSTGRES_MANAGED_BY_SNOWDAG "$snowdag_managed_postgres"
    } > "$airflow_env"
    chmod 600 "$airflow_env"
    echo "Snowflake Postgres Private Link metadata env: .snowdag/postgres_airflow.env"
    exit 0
  fi
fi

bootstrap_airflow_database "$SNOWDAG_POSTGRES_ADMIN_PASSWORD"
