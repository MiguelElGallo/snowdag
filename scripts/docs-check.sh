#!/usr/bin/env bash
set -euo pipefail

required_docs=(
  README.md
  docs/access-airflow.md
  docs/deploy.md
  docs/destroy-recreate.md
  docs/example-dag-pr.md
  docs/snowflake-components.md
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

required_patterns=(
  'README.md:Snowflake Postgres'
  'README.md:```mermaid'
  'docs/snowflake-components.md:```mermaid'
  'docs/snowflake-components.md:0.0.0.0/0'
  'docs/deploy.md:SNOWDAG_POSTGRES_USE_EAI=false'
  'docs/deploy.md:SNOWDAG_DIAGNOSTIC_NO_EAI=true'
  'docs/access-airflow.md:make screenshots'
  'docs/example-dag-pr.md:Metadata check'
  '.github/pull_request_template.md:Postgres connectivity mode'
)

required_targets=(
  check
  bootstrap
  postgres-bootstrap
  build
  push
  deploy
  verify
  service-info
  screenshots
  destroy
  destroy-metadata
  recreate
  docs-check
)

for item in "${required_patterns[@]}"; do
  doc="${item%%:*}"
  pattern="${item#*:}"
  if ! grep -Fq "$pattern" "$doc"; then
    echo "Documentation file $doc is missing required text: $pattern" >&2
    exit 1
  fi
done

for target in "${required_targets[@]}"; do
  if ! grep -Eq "^${target}:" Makefile; then
    echo "Make target documented or required by docs is missing: $target" >&2
    exit 1
  fi
done

python3 - <<'PY'
from pathlib import Path
import re
import sys

docs = [
    Path("README.md"),
    *Path("docs").glob("*.md"),
    Path(".github/pull_request_template.md"),
]

missing = []
for doc in docs:
    text = doc.read_text(encoding="utf-8")
    for match in re.finditer(r"!?\[[^\]]*\]\(([^)]+)\)", text):
        target = match.group(1).split("#", 1)[0].strip()
        if not target or "://" in target or target.startswith("mailto:"):
            continue
        path = (doc.parent / target).resolve()
        if not path.exists():
            missing.append(f"{doc}: missing link target {target}")

if missing:
    for item in missing:
        print(item, file=sys.stderr)
    sys.exit(1)
PY

echo "Documentation files and required content are present."
