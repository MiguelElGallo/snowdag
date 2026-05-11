#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

full_image_url="$(image_url)"
registry_host="${full_image_url%%/*}"

if [[ -z "${DOCKER_HOST:-}" ]]; then
  active_docker_context="$(docker context show 2>/dev/null || true)"
  if [[ -n "$active_docker_context" ]]; then
    active_docker_host="$(docker context inspect "$active_docker_context" --format '{{ .Endpoints.docker.Host }}' 2>/dev/null || true)"
    if [[ -n "$active_docker_host" && "$active_docker_host" != "<no value>" ]]; then
      export DOCKER_HOST="$active_docker_host"
    fi
  fi
fi

export DOCKER_CONFIG="${DOCKER_CONFIG:-$SNOWDAG_WORK_DIR/docker-config}"
mkdir -p "$DOCKER_CONFIG"

snowflake_cli_python() {
  if [[ -n "${SNOWFLAKE_CLI_PYTHON:-}" ]]; then
    printf "%s\n" "$SNOWFLAKE_CLI_PYTHON"
    return
  fi

  local snow_bin snow_real candidate
  snow_bin="$(command -v snow)"
  snow_real="$(python3 -c 'import os, sys; print(os.path.realpath(sys.argv[1]))' "$snow_bin" 2>/dev/null || printf "%s" "$snow_bin")"
  candidate="$(dirname "$snow_real")/python"
  if [[ -x "$candidate" ]]; then
    printf "%s\n" "$candidate"
  else
    printf "%s\n" python3
  fi
}

write_session_token_auth() {
  local python_bin
  python_bin="$(snowflake_cli_python)"
  SNOWFLAKE_CONNECTION="$SNOWFLAKE_CONNECTION" \
  SNOWFLAKE_CONFIG_PATH="${SNOWFLAKE_CONFIG_PATH:-$HOME/.snowflake/config.toml}" \
  SNOWDAG_REGISTRY_HOST="$registry_host" \
  DOCKER_CONFIG="$DOCKER_CONFIG" \
  "$python_bin" - <<'PY'
import base64
import json
import os
from pathlib import Path
import tomllib

import snowflake.connector

connection_name = os.environ["SNOWFLAKE_CONNECTION"]
config_path = Path(os.environ["SNOWFLAKE_CONFIG_PATH"]).expanduser()
registry_host = os.environ["SNOWDAG_REGISTRY_HOST"]
docker_config_dir = Path(os.environ["DOCKER_CONFIG"]).expanduser()

with config_path.open("rb") as fh:
    config = tomllib.load(fh)

connection = config["connections"][connection_name]
allowed_keys = {
    "account",
    "user",
    "role",
    "warehouse",
    "database",
    "schema",
    "authenticator",
    "private_key_file",
    "token_file_path",
}
connect_kwargs = {key: value for key, value in connection.items() if key in allowed_keys}

conn = snowflake.connector.connect(**connect_kwargs)
with conn.cursor() as cur:
    cur.execute("alter session set PYTHON_CONNECTOR_QUERY_RESULT_FORMAT = 'json'")

# Keep the issued token valid for Docker after this helper process exits.
conn._all_async_queries_finished = lambda: False  # noqa: SLF001
token_data = conn._rest._token_request("ISSUE")["data"]  # noqa: SLF001

token = {
    "token": token_data["sessionToken"],
    "expires_in": token_data["validityInSecondsST"],
}
auth = base64.b64encode(
    f"0sessiontoken:{json.dumps(token, separators=(',', ':'))}".encode("utf-8")
).decode("utf-8")

docker_config_dir.mkdir(parents=True, exist_ok=True)
config_file = docker_config_dir / "config.json"
if config_file.exists():
    try:
        docker_config = json.loads(config_file.read_text(encoding="utf-8"))
    except json.JSONDecodeError:
        docker_config = {}
else:
    docker_config = {}

docker_config.setdefault("auths", {})[registry_host] = {"auth": auth}
config_file.write_text(json.dumps(docker_config, indent=2) + "\n", encoding="utf-8")
PY
}

if [[ -n "${SNOWFLAKE_REGISTRY_PAT_FILE:-}" ]]; then
  docker login "$registry_host" -u USER --password-stdin < "$SNOWFLAKE_REGISTRY_PAT_FILE"
elif [[ -n "${SNOWFLAKE_REGISTRY_TOKEN:-}" ]]; then
  printf "%s" "$SNOWFLAKE_REGISTRY_TOKEN" | docker login "$registry_host" -u USER --password-stdin
else
  write_session_token_auth
fi

docker tag "$SNOWDAG_IMAGE_NAME:$SNOWDAG_IMAGE_TAG" "$full_image_url"
docker push "$full_image_url"

echo "Pushed image: $full_image_url"
