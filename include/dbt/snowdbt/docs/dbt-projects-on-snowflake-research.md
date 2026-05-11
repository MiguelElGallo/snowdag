# dbt Projects on Snowflake Research

Research date: 2026-04-27

## Practical takeaways

- A Snowflake `DBT PROJECT` is a schema-level Snowflake object that stores versioned dbt project source files. Treat it as the deployable runtime artifact, not as the Git repository itself.
- Project object file versions are immutable. Production runs are stable until someone explicitly deploys a new version.
- Editing in a Snowflake workspace does not automatically update the connected project object. Deployment is an explicit create/update step.
- The Snowflake UI is useful for workspace editing, lineage inspection, ad hoc runs, and scheduled task setup. Automation should use SQL or Snowflake CLI so updates are repeatable and tied to Git events.
- Access control has two layers: privileges on the `DBT PROJECT` object itself and privileges of the role/user that compile and execute the project against warehouses, databases, schemas, and referenced objects.

## Core concepts

Snowflake defines a `DBT PROJECT` as a schema-level object containing versioned source files for a dbt project. It can be connected to a Snowflake workspace, or managed independently through SQL and Snowflake CLI. The object supports Snowflake RBAC and normal lifecycle operations such as create, alter, execute, show, describe, and drop.

Snowflake Workspaces are a Snowsight web IDE for Git-connected dbt development. They can initialize a new dbt project, open an existing Git-backed project, run or test code, visualize the DAG, and connect to a dbt project object for deployment.

Every dbt project folder used by Workspaces must include:

- `dbt_project.yml`
- `profiles.yml`

For dbt Projects on Snowflake, `profiles.yml` must define a Snowflake target with `warehouse`, `database`, `schema`, `role`, and `type: snowflake`. Snowflake notes that unlike dbt Core, the Snowflake `account` and `user` values can be empty or arbitrary because execution happens inside Snowflake account/user context.

## Object versioning

Snowflake stores project object versions under:

```text
snow://dbt/<database>.<schema>.<project>/versions/<version_id>
```

Version identifiers include:

- `VERSION$num`, starting at `VERSION$1` and incrementing for each new project object version.
- `LAST`, pointing to the newest version.
- `FIRST`, pointing to the oldest version.
- Custom version aliases created through `ALTER DBT PROJECT ... ADD VERSION`.

Versioning is separate from the dbt Core runtime version. A project object can have immutable source-file versions while also pinning or changing the dbt runtime version used to execute them.

`CREATE OR REPLACE DBT PROJECT` is a reset operation: it recreates the object, resets the version identifier to `VERSION$1`, and removes version aliases. Prefer adding versions for normal deployment history.

## Update behavior

dbt project objects do not auto-update when files change in a workspace or Git branch. A new version is added only through an explicit deployment path:

- Snowsight deploy from a workspace.
- SQL `ALTER DBT PROJECT ... ADD VERSION FROM ...`.
- Snowflake CLI `snow dbt deploy`, with `--force` when updating an existing object.

Snowflake recommends production pipelines use a project object scheduled by a task. Because project object versions are immutable, scheduled runs execute the same files until a new version is intentionally added.

For Git-backed SQL deployment, the pattern is:

```sql
ALTER GIT REPOSITORY sales_db.integrations_schema.sales_dbt_git_stage FETCH;

ALTER DBT PROJECT mydb.my_dbt_projects_schema.my_dbt_project
  ADD VERSION
  FROM '@sales_db.integrations_schema.sales_dbt_git_stage/branches/main/sales_dbt_project';
```

For CLI deployment, the pattern is:

```bash
snow dbt deploy my_dbt_project --source ./dbt/project --default-target prod --force
```

## Access control

Common project-object privileges:

```sql
GRANT CREATE DBT PROJECT ON SCHEMA my_database.my_schema TO ROLE my_role;
GRANT OWNERSHIP ON DBT PROJECT my_dbt_project_object TO ROLE my_role;
GRANT USAGE ON DBT PROJECT my_dbt_project_object TO ROLE my_role;
GRANT MONITOR ON DBT PROJECT my_dbt_project_object TO ROLE my_role;
```

Use these as separate concerns:

- `CREATE DBT PROJECT` on schema: allows creating/deploying project objects.
- `OWNERSHIP` on project: allows altering, dropping, and connecting a workspace to the project object.
- `USAGE` on project: allows executing the object and listing or reading files.
- `MONITOR` on project: allows viewing project details, run history, and monitoring in Snowsight.

Deployment and execution also require the role in the active profile target to have the underlying Snowflake privileges: warehouse usage, database/schema access, object creation/modification privileges for dbt materializations, and access to all referenced upstream objects.

For SQL/CLI execution, Snowflake says `EXECUTE DBT PROJECT` uses the role from the selected `profiles.yml` output, and is further restricted by privileges granted to the Snowflake user calling the command. Both the caller and the profile role must have the necessary privileges.

Scheduled execution from Workspaces creates user-managed Snowflake tasks. Tasks run with task owner privileges and are not associated with the scheduling user at run time, so task ownership should be deliberate.

## UI vs automation

Use Snowsight Workspaces for:

- Developer exploration and editing.
- Running dbt commands interactively.
- Visualizing lineage and inspecting compiled SQL.
- Connecting a workspace to a dbt project object.
- Creating or viewing Snowflake task schedules for a project object.

Use SQL or Snowflake CLI automation for:

- Pull-request CI against a dev target.
- Controlled deployments to test/prod targets.
- Repeatable project object version creation.
- GitHub Actions or other CI/CD runners.
- Auditable promotion from Git branches to Snowflake project-object versions.

Recommended operating model:

1. Keep Git as the source of truth.
2. Use Workspaces as an IDE and inspection surface.
3. Use CI/CD with Snowflake CLI for repeatable deployment.
4. Use Snowflake tasks to schedule production execution of deployed project objects.
5. Avoid relying on manual UI deployment as the normal production release process.

## Runtime versions

Snowflake supports specific managed dbt Core versions for dbt Projects on Snowflake. As of the researched documentation, Snowflake lists `1.10.15` and `1.9.4` as supported dbt Core versions. Verify with:

```sql
SELECT SYSTEM$SUPPORTED_DBT_VERSIONS();
```

Version controls:

- Account default: `ALTER ACCOUNT SET DEFAULT_DBT_VERSION = '1.10.15';`
- Project default: `CREATE DBT PROJECT ... DBT_VERSION = '1.10.15';`
- Project update: `ALTER DBT PROJECT my_dbt_project SET DBT_VERSION = '1.10.15';`
- Per-run override: specify `DBT_VERSION` on `EXECUTE DBT PROJECT`.

## Source links

- [dbt Projects on Snowflake overview](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake)
- [Understand dbt project objects](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-understanding-dbt-project-objects)
- [Versions for dbt project objects and files](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-object-versions)
- [Deploy dbt project objects](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-deploy)
- [Access control for dbt projects on Snowflake](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-access-control)
- [Workspaces for dbt Projects on Snowflake](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-using-workspaces)
- [CI/CD integrations on dbt Projects on Snowflake](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-ci-cd)
- [Managing dbt Projects on Snowflake using Snowflake CLI](https://docs.snowflake.com/en/developer-guide/snowflake-cli/data-pipelines/dbt-projects)
- [Supported dbt Core versions for dbt Projects on Snowflake](https://docs.snowflake.com/en/user-guide/data-engineering/dbt-projects-on-snowflake-dbt-core-versions)
