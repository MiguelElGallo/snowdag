#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

snow_sql -f sql/90_destroy.sql
