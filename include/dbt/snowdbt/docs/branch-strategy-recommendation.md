# Branch Strategy Recommendation

Research date: 2026-04-27

## Recommendation

Use a simple trunk-based flow:

- `main`: protected, production-ready, deployable at all times.
- `feature/*`: short-lived developer branches opened as pull requests into `main`.
- dbt targets: `dev`, `test`, and `prod`.

Do not add a long-lived `staging` branch initially. Use a `test` Snowflake target/environment for pre-production validation from `main` or from release workflows. Add a long-lived `staging` branch later only if the team needs batched release promotion, business signoff windows, or multiple changes grouped before production.

## Why this fits

Snowflake dbt project objects already provide immutable deployable versions. That reduces the need for branch complexity: production stability should come from protected `main`, CI checks, explicit deployment, and Snowflake project object versioning.

This strategy keeps the workflow easy to reason about:

1. Developers branch from `main`.
2. Pull requests run CI against `dev` or an isolated PR schema.
3. Merge to `main` deploys a validated project object version to `test`.
4. A production promotion step deploys the same Git SHA to `prod`.
5. Snowflake tasks run the production project object on schedule.

## Branches

### `main`

Purpose:

- Source of truth for production-ready dbt code.
- Only branch allowed to deploy to `prod`.
- Protected with required pull request review and required CI.

Rules:

- No direct commits.
- Require dbt parse/compile/build/test checks before merge.
- Require review for model changes that affect marts or access-sensitive data.
- Tag or record the Git SHA used for each production project object deployment.

### `feature/*`

Purpose:

- Development and review for one coherent change.

Rules:

- Branch from current `main`.
- Keep branches short-lived.
- Open pull request early if the change affects shared models.
- CI deploys and runs against a dev or PR-specific schema.
- Delete after merge.

Example names:

```text
feature/customer-dim-cleanup
feature/add-orders-tests
feature/snowflake-project-object-deploy
```

## dbt targets

### `dev`

Purpose:

- Local development, Snowflake Workspace execution, and PR validation.

Recommended Snowflake mapping:

- Database: development database, or shared non-prod database.
- Schema: developer-specific or PR-specific schema, such as `dbt_<user>` or `pr_<number>`.
- Role: developer or CI role with non-prod object privileges.
- Warehouse: small development warehouse.

Behavior:

- Safe to rebuild frequently.
- May contain temporary or partial outputs.
- Should never serve downstream production consumers.

### `test`

Purpose:

- Pre-production validation from protected code.
- Production-like deployment target without production consumers.

Recommended Snowflake mapping:

- Database: test/pre-prod database, or test schemas isolated from prod.
- Schema: stable test schema names.
- Role: a test deployer role for project object versioning and a separate test runner role for dbt execution.
- Warehouse: representative but cost-controlled warehouse.

Behavior:

- Runs after merge to `main` or before prod promotion.
- Uses the same dbt commands expected in production.
- Validates project object deployment, runtime version, profile target, and Snowflake task definitions.

### `prod`

Purpose:

- Production scheduled execution.
- Source of truth for downstream consumers.

Recommended Snowflake mapping:

- Database: production database.
- Schema: production schemas.
- Role: a prod deployer role for project object versioning and a separate prod runner role for dbt execution and task ownership.
- Warehouse: production warehouse sized for scheduled workload.

Behavior:

- Only deploy from protected `main`.
- Deploy by creating a new immutable Snowflake dbt project object version.
- Execute on schedule through Snowflake tasks.
- Manual runs should be exceptional and auditable.

## CI/CD flow

### Pull request

Run against `dev` or PR-specific target:

```bash
snow dbt deploy snowdbt_pr_${PR_NUMBER} --source . --default-target dev --force
snow sql -q "EXECUTE DBT PROJECT SNOWDBT_DEV.DBT_PROJECTS.snowdbt_pr_${PR_NUMBER} DBT_VERSION = '1.10.15' ARGS = \$\$build --target dev\$\$;"
```

For small projects, `dbt build` is often enough. As model volume grows, use selectors and state-aware patterns where supported by the chosen runtime.

### Merge to `main`

Deploy and validate test:

```bash
snow dbt deploy --role SNOWDBT_TEST_DEPLOYER snowdbt_test --source . --default-target test --force
snow sql --role SNOWDBT_TEST_RUNNER -q "EXECUTE DBT PROJECT SNOWDBT_TEST.DBT_PROJECTS.snowdbt_test DBT_VERSION = '1.10.15' ARGS = \$\$build --target test\$\$;"
```

### Promote to production

Deploy the same reviewed Git SHA to prod:

```bash
snow dbt deploy --role SNOWDBT_PROD_DEPLOYER snowdbt_prod --source . --default-target prod --force
snow sql --role SNOWDBT_PROD_RUNNER -q "EXECUTE DBT PROJECT SNOWDBT_PROD.DBT_PROJECTS.snowdbt_prod DBT_VERSION = '1.10.15' ARGS = \$\$build --target prod\$\$;"
```

Production scheduling should execute the prod project object through Snowflake tasks, rather than depending on a CI runner for normal scheduled runs.

## Access-control recommendation

Use separate roles:

- Developer role: can build in personal or dev schemas only.
- PR CI role: can create/update PR project objects and PR schemas in dev.
- Dev CI role: can create/update shared dev project objects only.
- Test deploy role: can create/update test project objects, but cannot write test model output schemas.
- Test runner role: can execute test dbt builds, but cannot deploy prod project versions.
- Prod deploy role: can create/update prod project object versions from tested commits or protected tags.
- Prod runner role: owns scheduled tasks and has only the privileges needed to run production dbt.
- Monitor role: can inspect project object details and run history without owning deployment.

Avoid giving broad ownership of prod project objects to interactive developer roles.

## When to add a `staging` branch

Add a long-lived `staging` branch only if one of these becomes true:

- Multiple PRs need to be batched and audited together before production.
- Business users require a stable pre-prod branch for acceptance testing.
- Releases happen on a fixed cadence and `main` must lag behind tested work.
- The team wants a Write-Audit-Publish workflow where `staging` mirrors prod until a release is published to `main`.

If added later, follow dbt Labs' documented staging pattern:

```text
feature/* -> staging -> main
```

In that model, `staging` maps to the `test` target and `main` maps to `prod`. Protect `staging` similarly to `main`.

## Source links

- [Snowflake CI/CD integrations on dbt Projects](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-ci-cd)
- [Snowflake deploy dbt project objects](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-deploy)
- [Snowflake project object versions](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-object-versions)
- [Snowflake access control for dbt projects](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-access-control)
- [dbt deployment environments](https://docs.getdbt.com/docs/deploy/deploy-environments)
- [dbt target variable reference](https://docs.getdbt.com/reference/dbt-jinja-functions/target)
- [dbt-labs/jaffle-shop Write-Audit-Publish reference](https://github.com/dbt-labs/jaffle-shop)
