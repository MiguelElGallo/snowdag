# snowdag

Deploy Airflow, dbt, and Snowpark into Snowpark Container Services.

You build one Airflow service in Snowflake. It starts one DAG, builds a small
dbt project, and writes a Snowpark summary row you can verify from SQL.

That service runs the `snowdag_dbt_snowpark` DAG:

```text
start -> snowdbt_build -> snowpark_summary -> finish
```

The DAG builds the vendored `snowdbt` dbt project, then runs a Snowpark Python
summary task over the dbt marts.

> [!NOTE]
> This README is the fast path. If this is your first run, keep
> [Deploy Step By Step](docs/deploy.md) open next to it.

## What You Get

After a successful run, you have:

* A public Airflow URL served by Snowpark Container Services.
* One unpaused `snowdag_dbt_snowpark` DAG.
* Airflow metadata stored in managed Snowflake Postgres.
* dbt marts in `SNOWDBT_DEV.ANALYTICS`.
* A Snowpark summary row in `SNOWDAG_APP_DB.OPERATIONS`.
* Local screenshot evidence in `.snowdag/screenshots/`.

The latest DAG run should show successful tasks:

![Airflow Grid view showing a successful snowdag run](docs/assets/airflow-grid-1920.png)

Screenshots are useful for reviewers, but `make verify` is the data proof.

## The Shape

The deployment has a small shape on purpose.

```mermaid
flowchart LR
    CLI["Snowflake CLI<br/>and Docker"] --> Repo["Snowflake image repository"]
    CLI --> Pg["Snowflake Postgres<br/>Airflow metadata"]
    CLI --> Sec["Snowflake Secrets<br/>Airflow keys and DB password"]
    Repo --> Service["Airflow service<br/>in Snowpark Container Services"]
    Sec --> Service
    Service --> Pg
    Service --> DAG["DAG<br/>snowdag_dbt_snowpark"]
    DAG --> DBT["dbt project<br/>snowdbt"]
    DBT --> Marts["Snowflake marts<br/>SNOWDBT_DEV.ANALYTICS"]
    Marts --> Summary["Snowpark summary task"]
    Summary --> Ops["SNOWDAG_APP_DB.OPERATIONS<br/>SNOWPARK_SUMMARIES"]
```

The first-run path is just a sequence of Make targets:

```mermaid
flowchart LR
    Configure["configure .env"] --> Check["make check"]
    Check --> Bootstrap["make bootstrap"]
    Bootstrap --> Metadata["make postgres-bootstrap"]
    Metadata --> Build["make build"]
    Build --> Push["make push"]
    Push --> Deploy["make deploy"]
    Deploy --> Verify["make verify"]
    Verify --> Airflow["make service-info<br/>make screenshots"]
```

The service contains:

* Airflow and its scheduler/webserver.
* Astronomer Cosmos for dbt task rendering.
* The vendored `include/dbt/snowdbt` project.
* The DAG in `include/dags/snowdag_dbt_snowpark.py`.
* Snowpark Python for the final summary task.

## Requirements

You should already have:

* Snowflake CLI.
* Docker with Buildx.
* `make`.
* `psql` if you use public CIDR mode or an existing instance that needs a
  separate Airflow database/user bootstrap.
* A Snowflake account with Snowpark Container Services enabled.
* A Snowflake role that can create warehouses, databases, image repositories,
  compute pools, services, service endpoints, roles, secrets, network rules,
  external access integrations, and Postgres instances.

This repo creates the demo warehouse, compute pool, image repository, service,
roles, and `SNOWDBT_*` databases for you.

> [!IMPORTANT]
> If Airflow reaches Snowflake Postgres through a public host, the running SPCS
> service needs an external access integration. `SNOWDAG_POSTGRES_USE_EAI=false`
> is only a diagnostic escape hatch for accounts that reject EAI creation; it is
> not proof that the service can reach Postgres. Deploy requires
> `SNOWDAG_DIAGNOSTIC_NO_EAI=true` before it will use that mode.

Check that the Snowflake CLI can connect:

```bash
snow connection test --connection "<your-snowflake-cli-connection>"
```

## Configure

Create a local environment file:

```bash
cp .env.example .env
```

Set your Snowflake CLI connection name:

```text
SNOWFLAKE_CONNECTION=your-snowflake-cli-connection
```

That connection is used by every Make target.

You can also set image values before building:

```text
SNOWDAG_IMAGE_NAME=snowdag-airflow
SNOWDAG_IMAGE_TAG=dev
```

> [!TIP]
> Keep the first run simple. Change image names, tags, or registry token
> settings after `make verify` passes once.

## Check

Run:

```bash
make check
```

This target checks:

* Required local commands.
* The Snowflake connection.
* Docker availability.

## Bootstrap Snowflake

Run:

```bash
make bootstrap
```

This creates the SnowDAG runtime objects:

* `SNOWDAG_APP_DB`
* `SNOWDAG_APP_DB.IMAGES.AIRFLOW_REPOSITORY`
* `SNOWDAG_APP_DB.SERVICES`
* `SNOWDAG_APP_DB.OPERATIONS`
* `SNOWDAG_POOL`
* `SNOWDAG_WH`
* `SNOWDAG_SERVICE_ROLE`
* `SNOWDAG_VIEWER`
* `SNOWDAG_SECURITY_DB`
* Snowflake Secret and networking schemas for Airflow metadata credentials

It also creates the dbt target databases:

* `SNOWDBT_DEV`
* `SNOWDBT_TEST`
* `SNOWDBT_PROD`

## Bootstrap Airflow Metadata

Airflow needs a PostgreSQL metadata database. SnowDAG uses managed Snowflake
Postgres for that backend.

For a new managed instance, run:

```bash
make postgres-bootstrap
```

The default bootstrap path uses Snowflake Postgres Private Link for SPCS. It
does not expose the Postgres instance to public internet ingress.

If Private Link is not available in your account, use public CIDR mode with a
restrictive allowlist:

```text
SNOWDAG_POSTGRES_CONNECTIVITY=public_cidr
SNOWDAG_POSTGRES_INGRESS_CIDRS=203.0.113.10/32
```

For a disposable lab, SnowDAG can intentionally open the Snowflake Postgres
policy broadly:

```text
SNOWDAG_POSTGRES_CONNECTIVITY=public_cidr
SNOWDAG_POSTGRES_INGRESS_CIDRS=0.0.0.0/0
SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS=true
SNOWDAG_POSTGRES_SSLMODE=require
```

The script creates `SNOWDAG_AIRFLOW_METADATA`, configures the SPCS network path,
and writes the generated local metadata connection settings to
`.snowdag/postgres_airflow.env`.

Public CIDR mode creates a dedicated `airflow_metadata` database and user when
the admin Postgres connection is reachable. Private Link-only mode can use the
Snowflake-generated application credential and the default `postgres` database.

The tutorial default uses `SNOWDAG_POSTGRES_SSLMODE=require` so first deploys do
not depend on a mounted certificate file. For production, mount the account root
certificate into the Airflow container and move to `verify-full`.

> [!IMPORTANT]
> Do not use `0.0.0.0/0` for production Snowflake Postgres ingress. It is only
> for a short-lived demo with generated credentials and explicit cleanup.
>
> A workstation `psql` test only proves the Postgres ingress policy. The release
> proof is the Airflow service log line `Airflow metadata database: PostgreSQL`
> followed by a successful `make verify`.
>
> Generated metadata settings include a SnowDAG-managed marker only when the
> bootstrap created the Postgres instance. Shared or operator-provided instances
> require an explicit confirmation before `make destroy-metadata` will drop them.

## Build

Build the Airflow image:

```bash
make build
```

The image is built for `linux/amd64`, which is required by Snowpark Container
Services.

The image includes Airflow, dbt, Cosmos, Snowpark Python, the DAG, and the
vendored `snowdbt` project.

## Push

Push the image to Snowflake:

```bash
make push
```

The script:

* Resolves the Snowflake image repository URL.
* Writes Docker registry auth from your Snowflake CLI connection.
* Tags the local image.
* Pushes it to `SNOWDAG_APP_DB.IMAGES.AIRFLOW_REPOSITORY`.

If your environment needs a static registry credential, set:

```text
SNOWFLAKE_REGISTRY_PAT_FILE=programmatic_access_token.txt
```

## Deploy

> [!IMPORTANT]
> `make deploy` starts a public Snowpark Container Services Airflow service
> with one running instance. The warehouse and compute pool can auto-resume
> while the demo exists. Run `make destroy` when you are done.

Create the Airflow service:

```bash
make deploy
```

This drops any old `SNOWDAG_APP_DB.SERVICES.AIRFLOW` service and creates a fresh
one with the pushed image.

The deploy script writes generated Airflow admin credentials to
`.snowdag/airflow_credentials.env`.

Deploy also writes the Airflow admin password, webserver key, Fernet key, and
Postgres password into Snowflake Secret objects. The service spec references
those secrets; it does not render the secret values into YAML.

When the container starts, it runs Airflow migrations against Snowflake
Postgres, refuses SQLite, unpauses the DAG, and triggers one run.

That's it. You do not need to manually trigger the first DAG run.

## What Runs

The deployment flow is:

```mermaid
sequenceDiagram
    participant User
    participant Make
    participant Snowflake
    participant Postgres as Snowflake Postgres
    participant SPCS as Snowpark Container Services
    participant Airflow
    participant dbt
    participant Snowpark

    User->>Make: make bootstrap
    Make->>Snowflake: create roles, warehouse, databases, pool, repository
    User->>Make: make postgres-bootstrap
    Make->>Postgres: prepare metadata credentials and network path
    User->>Make: make build
    Make->>Make: build linux/amd64 Airflow image
    User->>Make: make push
    Make->>Snowflake: push image to image repository
    User->>Make: make deploy
    Make->>SPCS: create AIRFLOW service
    SPCS->>Airflow: start scheduler and webserver
    Airflow->>Postgres: run metadata migrations
    Airflow->>dbt: run snowdbt build and tests
    dbt->>Snowflake: create marts in SNOWDBT_DEV.ANALYTICS
    Airflow->>Snowpark: run snowpark_summary task
    Snowpark->>Snowflake: write summary row
    User->>Make: make verify
    Make->>Snowflake: check service, marts, and summary row
```

The `snowdbt_build` task group builds from Snowflake sample TPC-H data.

It creates marts such as:

* `SNOWDBT_DEV.ANALYTICS.FCT_ORDERS`
* `SNOWDBT_DEV.ANALYTICS.DIM_CUSTOMER`
* `SNOWDBT_DEV.ANALYTICS.FCT_ORDER_ITEMS`

Then `snowpark_summary` reads those marts and writes one success row to
`SNOWDAG_APP_DB.OPERATIONS.SNOWPARK_SUMMARIES`.

## Verify

Run:

```bash
make verify
```

Verification polls until the startup DAG run finishes its visible Snowflake
side effects.

By default it tries for about 20 minutes. For slower accounts, increase
`SNOWDAG_VERIFY_ATTEMPTS` or `SNOWDAG_VERIFY_SLEEP_SECONDS`:

```bash
SNOWDAG_VERIFY_ATTEMPTS=90 SNOWDAG_VERIFY_SLEEP_SECONDS=30 make verify
```

It checks:

* The compute pool.
* The Airflow service.
* The service endpoint.
* The pushed image.
* The dbt marts in `SNOWDBT_DEV.ANALYTICS`.
* A Snowpark summary row written after the latest deploy.

If it passes, the full Airflow -> dbt -> Snowpark path worked.

The important rows look like this:

```text
object_name                              row_count
SNOWDBT_DEV.ANALYTICS.FCT_ORDERS          1500000
SNOWDBT_DEV.ANALYTICS.DIM_CUSTOMER          99996
SNOWDBT_DEV.ANALYTICS.FCT_ORDER_ITEMS     6001215

successful_snowpark_summary_rows_after_deploy  order_count  customer_count  order_item_count
1                                                  1500000           99996          6001215
```

## Open Airflow

Print the service URLs and login file:

```bash
make service-info
```

This works for the Airflow service now. It also lists any future public services
or plugin endpoints created in `SNOWDAG_APP_DB.SERVICES`.

If this is your first screenshot run, install Playwright locally:

```bash
npm install --no-save playwright
npx playwright install chromium
```

Then capture useful DAG screenshots:

```bash
make screenshots
```

Screenshots are written to `.snowdag/screenshots/`:

* `airflow-dags.png`
* `airflow-snowdag-grid.png`
* `airflow-snowdag-graph.png`

Use screenshots to show the Airflow state. Use `make verify` output to prove
the Snowflake data path.

## Destroy

> [!WARNING]
> `make destroy` drops the Snowflake objects created for this repo.

Drop the SnowDAG objects:

```bash
make destroy
```

Run the full cleanup and deployment loop:

```bash
make recreate
```

`make recreate` runs `destroy -> bootstrap`, then runs `postgres-bootstrap` only
when metadata settings are missing, then runs `build -> push -> deploy -> verify`.
It drops and rebuilds the runtime objects, but it intentionally reuses existing
Airflow metadata when `.snowdag/postgres_airflow.env` or equivalent `.env`
settings are present. For a true clean slate, run `make destroy-metadata`, then
run the first-run path including `make postgres-bootstrap`.

> [!IMPORTANT]
> The Airflow service runs one Snowpark Container Services instance while the
> demo exists. Run `make destroy` when you are done to stop the service, compute
> pool, warehouse, app database, roles, and `SNOWDBT_*` demo databases.

## Check the Docs

Run:

```bash
make docs-check
```

This lightweight check confirms the required documentation files are present.

## Make Targets

Use these targets from the repo root:

| Target | What it does | Safe to rerun? | Spend or impact |
| --- | --- | --- | --- |
| `make check` | Checks local tools, Snowflake CLI access, and Docker. | Yes | No objects created. |
| `make bootstrap` | Creates or repairs Snowflake roles, databases, warehouse, pool, image repository, and operations tables. | Yes | Creates demo objects. |
| `make postgres-bootstrap` | Creates or validates Snowflake Postgres metadata, networking, and local metadata env files. | Yes | May create or alter Postgres/network objects. |
| `make build` | Builds the Airflow image for `linux/amd64`. | Yes | Local Docker work. |
| `make push` | Pushes the image to the Snowflake image repository. | Yes | Writes a new image tag. |
| `make deploy` | Creates the Airflow service in Snowpark Container Services. | Yes | Starts one service instance. |
| `make verify` | Waits for dbt marts and the Snowpark summary row. | Yes | Uses the warehouse. |
| `make service-info` | Prints service endpoint URLs and Airflow login details. | Yes | Metadata only. |
| `make screenshots` | Captures Airflow DAG screenshots into `.snowdag/screenshots/`. | Yes | Opens the Airflow endpoint. |
| `make destroy` | Drops objects created by this repo. | No | Destructive cleanup. |
| `make destroy-metadata` | Drops Snowflake Postgres metadata and security objects. | No | Deletes Airflow history and credentials. |
| `make recreate` | Runs destroy, bootstrap, metadata bootstrap when needed, build, push, deploy, and verify. | No | Destructive runtime rebuild. |
| `make docs-check` | Checks that the expected documentation files exist. | Yes | Local docs check. |

## More Detail

* [Deploy step by step](docs/deploy.md)
* [Open Airflow](docs/access-airflow.md)
* [Example DAG PR](docs/example-dag-pr.md)
* [Snowflake component logic](docs/snowflake-components.md)
* [Destroy and recreate](docs/destroy-recreate.md)
* [How it works](docs/how-it-works.md)
* [Troubleshooting](docs/troubleshooting.md)
