#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

docker buildx build \
  --platform linux/amd64 \
  -t "$SNOWDAG_IMAGE_NAME:$SNOWDAG_IMAGE_TAG" \
  -f docker/airflow/Dockerfile \
  --load \
  .
