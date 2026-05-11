#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

./scripts/destroy.sh
./scripts/bootstrap.sh
./scripts/build-image.sh
./scripts/push-image.sh
./scripts/deploy.sh
./scripts/verify.sh
