# snowdag

Deploy Airflow, dbt, and Snowpark into Snowpark Container Services.

You build one Airflow service in Snowflake.

That service runs the `snowdag_dbt_snowpark` DAG:

```text
start -> snowdbt_build -> snowpark_summary -> finish
```

The DAG builds the vendored `snowdbt` dbt project, then runs a Snowpark Python
summary task over the dbt marts.

> [!NOTE]
> This README is the fast path. For more detail, use the docs links at the end.

## The Shape

The deployment has a small shape on purpose.

```mermaid
flowchart LR
    CLI["Snowflake CLI<br/>and Docker"] --> Repo["Snowflake image repository"]
    Repo --> Service["Airflow service<br/>in Snowpark Container Services"]
    Service --> DAG["DAG<br/>snowdag_dbt_snowpark"]
    DAG --> DBT["dbt project<br/>snowdbt"]
    DBT --> Marts["Snowflake marts<br/>SNOWDBT_DEV.ANALYTICS"]
    Marts --> Summary["Snowpark summary task"]
    Summary --> Ops["SNOWDAG_APP_DB.OPERATIONS<br/>SNOWPARK_SUMMARIES"]
```

The service contains:

* Airflow and its scheduler/webserver.
* Astronomer Cosmos for dbt task rendering.
* The vendored `include/dbt/snowdbt` project.
* The DAG in `include/dags/snowdag_dbt_snowpark.py`.
* Snowpark Python for the final summary task.

## Requirements

Install these first:

* Snowflake CLI.
* Docker with Buildx.
* `make`.
* A Snowflake account with Snowpark Container Services enabled.
* A Snowflake role that can create warehouses, databases, image repositories,
  compute pools, services, service endpoints, and roles.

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

It also creates the dbt target databases:

* `SNOWDBT_DEV`
* `SNOWDBT_TEST`
* `SNOWDBT_PROD`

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

Create the Airflow service:

```bash
make deploy
```

This drops any old `SNOWDAG_APP_DB.SERVICES.AIRFLOW` service and creates a fresh
one with the pushed image.

The deploy script writes generated Airflow admin credentials to
`.snowdag/airflow_credentials.env`.

When the container starts, it initializes Airflow, unpauses the DAG, and triggers
one run.

## What Runs

The deployment flow is:

```mermaid
sequenceDiagram
    participant User
    participant Make
    participant Snowflake
    participant SPCS as Snowpark Container Services
    participant Airflow
    participant dbt
    participant Snowpark

    User->>Make: make bootstrap
    Make->>Snowflake: create roles, warehouse, databases, pool, repository
    User->>Make: make build
    Make->>Make: build linux/amd64 Airflow image
    User->>Make: make push
    Make->>Snowflake: push image to image repository
    User->>Make: make deploy
    Make->>SPCS: create AIRFLOW service
    SPCS->>Airflow: start scheduler and webserver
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

It checks:

* The compute pool.
* The Airflow service.
* The service endpoint.
* The pushed image.
* The dbt marts in `SNOWDBT_DEV.ANALYTICS`.
* A Snowpark summary row written after the latest deploy.

If it passes, the full Airflow -> dbt -> Snowpark path worked.

## Open Airflow

Print the service URLs and login file:

```bash
make service-info
```

This works for the Airflow service now. It also lists any future public services
or plugin endpoints created in `SNOWDAG_APP_DB.SERVICES`.

Capture useful DAG screenshots:

```bash
make screenshots
```

Screenshots are written to `.snowdag/screenshots/`.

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

`make recreate` runs `destroy -> bootstrap -> build -> push -> deploy -> verify`.
It drops the demo databases and runtime objects before creating them again.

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

| Target | What it does |
| --- | --- |
| `make check` | Checks local tools, Snowflake CLI access, and Docker. |
| `make bootstrap` | Creates Snowflake roles, databases, warehouse, pool, image repository, and operations tables. |
| `make build` | Builds the Airflow image for `linux/amd64`. |
| `make push` | Pushes the image to the Snowflake image repository. |
| `make deploy` | Creates the Airflow service in Snowpark Container Services. |
| `make verify` | Waits for dbt marts and the Snowpark summary row. |
| `make service-info` | Prints service endpoint URLs and Airflow login details. |
| `make screenshots` | Captures Airflow DAG screenshots into `.snowdag/screenshots/`. |
| `make destroy` | Drops objects created by this repo. |
| `make recreate` | Runs destroy, bootstrap, build, push, deploy, and verify. |
| `make docs-check` | Checks that the expected documentation files exist. |

## More Detail

* [Deploy step by step](docs/deploy.md)
* [Open Airflow](docs/access-airflow.md)
* [Example DAG PR](docs/example-dag-pr.md)
* [Destroy and recreate](docs/destroy-recreate.md)
* [How it works](docs/how-it-works.md)
* [Troubleshooting](docs/troubleshooting.md)
