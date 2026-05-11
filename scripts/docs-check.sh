#!/usr/bin/env bash
set -euo pipefail

required_docs=(
  README.md
  docs/access-airflow.md
  docs/deploy.md
  docs/destroy-recreate.md
  docs/example-dag-pr.md
  docs/how-it-works.md
  docs/troubleshooting.md
  .github/pull_request_template.md
)

for doc in "${required_docs[@]}"; do
  if [[ ! -s "$doc" ]]; then
    echo "Missing or empty documentation file: $doc" >&2
    exit 1
  fi
done

echo "Documentation files are present."
