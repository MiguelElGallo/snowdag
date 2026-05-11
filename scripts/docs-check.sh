#!/usr/bin/env bash
set -euo pipefail

required_docs=(
  README.md
  docs/deploy.md
  docs/destroy-recreate.md
  docs/how-it-works.md
  docs/troubleshooting.md
)

for doc in "${required_docs[@]}"; do
  if [[ ! -s "$doc" ]]; then
    echo "Missing or empty documentation file: $doc" >&2
    exit 1
  fi
done

echo "Documentation files are present."
