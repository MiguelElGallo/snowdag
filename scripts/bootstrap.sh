#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

snow_sql -f sql/00_bootstrap.sql

repo_url="$(repository_url)"
echo "Image repository: $repo_url"
