## What Changed

- Describe the change.

## Why

- Explain why this helps.

## Validation

For docs-only changes, mark runtime checks `N/A` and explain why.

- [ ] `make docs-check`
- [ ] `make check` or N/A:
- [ ] `make postgres-bootstrap` or N/A:
- [ ] `make build` or N/A:
- [ ] `make push` or N/A:
- [ ] `make deploy` or N/A:
- [ ] `make verify` or N/A:

## Snowflake Impact

- Objects created or replaced:
- Warehouses or services used:
- Metadata database impact:
- Postgres connectivity mode: Private Link / restrictive public CIDR / temporary open lab / N/A
- If no-EAI diagnostic mode was used, why:
- If `0.0.0.0/0` was used, cleanup evidence:
- Cleanup needed:

## Evidence

- Airflow URL checked with `make service-info`:
- Screenshots captured with `make screenshots`:
- Airflow metadata log shows PostgreSQL:
- Row-count output from `make verify`:
