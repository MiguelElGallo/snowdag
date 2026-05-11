# Example dbt Repositories Research

Research date: 2026-04-27

## Practical takeaways

- Borrow structure and naming from mature example projects, but keep this repo smaller and Snowflake-native.
- Use the standard dbt layering pattern: sources, staging, intermediate, marts.
- Keep environment-specific behavior in targets, variables, and source/database configuration, not in duplicated model trees.
- Prefer CI/CD examples that deploy and run dbt through Snowflake CLI for dbt Projects on Snowflake.
- Use example repos for conventions, not as templates to copy wholesale.

## Repositories and examples reviewed

### dbt-labs/jaffle-shop

Jaffle Shop is dbt Labs' current sandbox project for learning dbt workflows across cloud warehouses, including Snowflake. It is useful because it demonstrates:

- A clean project shape for a small analytics project.
- Seeds as a simple way to load reference or synthetic example data.
- Use of dbt Cloud environments/jobs in the learning path.
- A documented Write-Audit-Publish flow with `main`, `staging`, and feature branches.
- Optional pre-commit and SQLFluff setup for local quality checks.

Patterns to borrow:

- Keep the project understandable before it is clever.
- Preserve a predictable model layer split.
- Use branch/environment separation to keep production stable.
- Document the expected setup and run commands near the code.

Do not copy:

- The full educational scaffolding.
- Sample-domain naming.
- dbt Cloud-specific workflow assumptions if this repo standardizes on Snowflake-native dbt project objects.

Source: [dbt-labs/jaffle-shop](https://github.com/dbt-labs/jaffle-shop)

### Snowflake dbt Projects CI/CD tutorial and CLI examples

Snowflake's dbt Projects on Snowflake docs provide the clearest automation pattern for this repo because they target Snowflake project objects directly. The CI/CD model is:

1. Developer opens or updates a pull request.
2. CI deploys a tester project object to a dev environment.
3. CI runs `dbt run` and `dbt test`.
4. Merge to `main` triggers CD.
5. CD updates the production dbt project object.
6. Snowflake tasks optionally schedule production execution.

Patterns to borrow:

- Store `profiles.yml` in the repo for Snowflake project object deployment, but keep secrets out.
- Use separate dev and prod Snowflake databases or schemas.
- Use Snowflake CLI in automation:

```bash
snow dbt deploy product_pipeline
snow dbt execute product_pipeline run
snow dbt execute product_pipeline test
```

- Treat `snow dbt deploy` as the mechanism that creates a new Snowflake project object version.

Source: [CI/CD integrations on dbt Projects on Snowflake](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-ci-cd)

### dbt project structure guide

dbt Labs' structure guide is useful as a baseline convention even when deployment runs through Snowflake. It reinforces that structure is a collaboration tool: make it obvious where a model belongs and what abstraction level it represents.

Patterns to borrow:

- `models/staging`: one-to-one cleanup and normalization of source objects.
- `models/intermediate`: purpose-built transformation steps that are not final business-facing models.
- `models/marts`: business-facing entities and aggregates.
- YAML files close to model folders for tests and docs.
- Consistent naming conventions so lineage is readable in the dbt DAG and Snowsight graph.

Source: [How we structure our dbt projects](https://docs.getdbt.com/best-practices/how-we-structure/1-guide-overview)

### GitLab Data Team analytics project

The GitLab Data Team public analytics project is a large real-world dbt project. It is valuable as a reference for what mature dbt governance can look like at scale, not as a direct model for a smaller repo.

Patterns to borrow selectively:

- Strong ownership conventions.
- Tests and documentation as normal development artifacts.
- Explicit separation of model domains and lifecycle concerns.
- Automation around model quality and review.

Avoid copying large-project complexity early. Only add governance mechanics when this repo has enough model volume or team size to justify them.

Source: [GitLab Data Team analytics project](https://gitlab.com/gitlab-data/analytics)

## Patterns to borrow for this repo

### Repository shape

Keep the codebase boring and predictable:

```text
models/
  staging/
  intermediate/
  marts/
seeds/
snapshots/
macros/
tests/
docs/
```

Within `models`, prefer domain or source grouping only when it reduces confusion. Avoid deep nesting until there are enough models to justify it.

### Model naming

Use conventional prefixes:

- `stg_` for staging models.
- `int_` for intermediate models.
- `dim_`, `fct_`, or domain-specific mart names for business-facing models.

This makes Snowflake's project DAG easier to scan and makes dbt selectors more useful.

### Documentation and tests

For each production-facing model:

- Define the model in YAML.
- Add at least primary key uniqueness/not-null tests when applicable.
- Document important columns.
- Add relationship tests where foreign-key logic matters.

For staging models:

- Test source keys and required fields.
- Normalize naming and types once.
- Keep business logic out unless it is source-specific cleanup.

### Environment configuration

Use targets for dev/test/prod differences:

- Different databases or schemas per environment.
- Different roles per environment.
- Different warehouses per environment.
- Optional environment variables for source database names.

Do not duplicate model SQL for each environment.

### Automation

Use automation for repeatability:

- Pull request: deploy/test against dev or isolated PR target.
- Merge to `main`: deploy a new test/prod project object version.
- Scheduled production run: Snowflake task executes the deployed project object.

Keep manual Snowsight runs available for diagnosis and ad hoc execution, not as the release process.

## Source links

- [dbt-labs/jaffle-shop](https://github.com/dbt-labs/jaffle-shop)
- [Snowflake CI/CD integrations on dbt Projects](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-ci-cd)
- [Snowflake CLI for dbt project objects](https://docs.snowflake.com/en/developer-guide/snowflake-cli/data-pipelines/dbt-projects)
- [dbt Labs project structure guide](https://docs.getdbt.com/best-practices/how-we-structure/1-guide-overview)
- [dbt target variable reference](https://docs.getdbt.com/reference/dbt-jinja-functions/target)
- [GitLab Data Team analytics project](https://gitlab.com/gitlab-data/analytics)
