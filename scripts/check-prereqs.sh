#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

for command in snow docker awk sed; do
  if ! command -v "$command" >/dev/null 2>&1; then
    echo "Missing required command: $command" >&2
    exit 1
  fi
done

snow_sql -q "SELECT CURRENT_ACCOUNT(), CURRENT_USER(), CURRENT_ROLE(), CURRENT_VERSION()"
docker version

echo "Prerequisites look usable."
