#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

./scripts/destroy.sh
./scripts/bootstrap.sh

if [[ -z "$SNOWDAG_POSTGRES_HOST" || ( -z "$SNOWDAG_POSTGRES_PASSWORD" && -z "$SNOWDAG_POSTGRES_PASSWORD_FILE" ) ]]; then
  ./scripts/bootstrap-postgres.sh
fi

./scripts/build-image.sh
./scripts/push-image.sh
./scripts/deploy.sh
./scripts/verify.sh
