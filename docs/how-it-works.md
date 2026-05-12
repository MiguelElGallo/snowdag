# How It Works

This repo adapts the Snowflake Airflow/dbt/Snowpark guide for Snowpark Container
Services.

## The Smallest Useful Shape

The deployment uses one Airflow container and one managed Snowflake Postgres
metadata database.

```text
Snowflake
├── Snowpark Container Services
│   └── Airflow service
│       ├── webserver
│       ├── scheduler
│       ├── snowdag_dbt_snowpark DAG
│       └── vendored snowdbt project
├── Snowflake Postgres
│   └── Airflow metadata database
└── Snowflake Secrets
    ├── Airflow web admin credentials
    ├── Airflow webserver key
    ├── Airflow Fernet key
    └── Postgres password
```

This is a tutorial shape. The service stays small, but the metadata is not tied
to the container filesystem.

## Airflow Metadata

Airflow 2.10.5 supports PostgreSQL metadata backends, and Snowflake Postgres
provides managed PostgreSQL inside Snowflake. SnowDAG connects with
`postgresql+psycopg2`, runs `airflow db migrate`, then verifies the database
connection before starting the webserver.

The image does not set a SQLite URL. The entrypoint refuses to start if a
SQLite URL appears in the runtime configuration.

## Snowflake Authentication Inside the Container

Snowpark Container Services gives the running container an OAuth token at:

```text
/snowflake/session/token
```

The dbt profile uses OAuth:

```yaml
authenticator: oauth
token: "{{ env_var('SNOWFLAKE_OAUTH_TOKEN') }}"
```

The wrapper at `/usr/local/bin/dbt-with-spcs-token` reads the SPCS token file,
sets `SNOWFLAKE_OAUTH_TOKEN`, and then runs `dbt`.

Cosmos is configured to invoke dbt through a subprocess, so this wrapper is used
for every dbt run and test task.

That keeps local Snowflake keys and passwords out of the image.

## The Airflow DAG

The DAG is:

```text
snowdag_dbt_snowpark
```

It has three stages:

```text
start -> snowdbt_build -> snowpark_summary -> finish
```

`snowdbt_build` uses Cosmos to run the dbt project in
`/opt/airflow/include/dbt/snowdbt`. Cosmos loads the baked dbt manifest, invokes
dbt through the token wrapper, and runs the dbt tests after the full build has
finished.

The DAG is manual-only in Airflow. The container entrypoint unpauses it and
retries the first trigger while the scheduler and webserver start.

`snowpark_summary` opens a Snowpark Python `Session` with the SPCS OAuth token,
sets a query tag, reads the dbt marts, and writes a success row to
`SNOWDAG_APP_DB.OPERATIONS.SNOWPARK_SUMMARIES`.

## The Included snowdbt Project

The vendored dbt project comes from `MiguelElGallo/snowdbt`.

It uses Snowflake sample TPC-H data and builds:

* Staging views in `RAW`.
* Snapshots in `SNAPSHOT`.
* Reporting marts in `ANALYTICS`.

The default DAG target is `dev`, so the first run uses `SNOWDBT_DEV`.

## Snowflake Objects

The bootstrap script creates the SnowDAG runtime objects:

```text
SNOWDAG_APP_DB.IMAGES.AIRFLOW_REPOSITORY
SNOWDAG_APP_DB.SERVICES.AIRFLOW
SNOWDAG_APP_DB.STAGES.SPECS
SNOWDAG_APP_DB.OPERATIONS.SNOWPARK_SUMMARIES
SNOWDAG_SECURITY_DB.SECRETS
SNOWDAG_SECURITY_DB.NETWORKING
SNOWDAG_AIRFLOW_METADATA
SNOWDAG_AIRFLOW_METADATA_EAI, when public-host egress is enabled
SNOWDAG_POOL
SNOWDAG_WH
SNOWDAG_SERVICE_ROLE
SNOWDAG_VIEWER
```

It also creates the dbt target databases:

```text
SNOWDBT_DEV
SNOWDBT_TEST
SNOWDBT_PROD
```

If old dbt objects already exist, bootstrap grants their ownership to
`SNOWDAG_SERVICE_ROLE` so the service can replace them on the next run.

## Why the Image Bakes Dependencies

SPCS services do not need package-install internet access for this demo.

The Docker image installs Airflow, Cosmos, dbt, and the Snowflake libraries at
build time. At runtime, the service needs Snowflake access for dbt/Snowpark and
a proven network path to Snowflake Postgres on port 5432.

For production, that network path should be Private Link or a tightly scoped
external access integration. A trial-account deployment with
`SNOWDAG_POSTGRES_USE_EAI=false` can render the service spec, but it does not
prove that the container can resolve or connect to a public Snowflake Postgres
host. Deploy requires `SNOWDAG_DIAGNOSTIC_NO_EAI=true` for that diagnostic path.
