# Deploy Step By Step

This page walks through the first working deployment.

## 1. Configure the Connection

Copy the example environment file:

```bash
cp .env.example .env
```

Set the connection name in `.env`:

```text
SNOWFLAKE_CONNECTION=your-snowflake-cli-connection
```

You can change names like `SNOWDAG_IMAGE_TAG` later. For the first run, keep the
defaults.

This demo deploys and verifies the `dev` dbt target. Keep `SNOWDAG_DBT_TARGET`
on `dev` unless you also update the Snowpark summary and verification SQL.

Airflow metadata is stored in Snowflake Postgres. The deploy script refuses to
start Airflow with SQLite.

## 2. Check the Tools

Run:

```bash
make check
```

You should see a successful Snowflake query and Docker version output.

## 3. Create the Snowflake Objects

Run:

```bash
make bootstrap
```

This creates the application database, image repository, compute pool, service
role, warehouse, and the `SNOWDBT_*` databases used by the included dbt project.

## 4. Create the Airflow Metadata Database

Airflow supports PostgreSQL metadata backends. SnowDAG uses managed Snowflake
Postgres so the metadata survives service rebuilds.

If SnowDAG should create the instance, run:

```bash
make postgres-bootstrap
```

The default path uses Snowflake Postgres Private Link for SPCS, creates or
validates `SNOWDAG_AIRFLOW_METADATA`, and writes the local connection settings
to `.snowdag/postgres_airflow.env`.

In public CIDR mode, or when the admin connection is reachable, the bootstrap
creates a dedicated `airflow_metadata` database and `airflow_metadata` user. In
Private Link-only mode, SnowDAG can use the Snowflake-generated application
credential and the default `postgres` database instead. The generated
`.snowdag/postgres_airflow.env` file is the source of truth for deploy.

If Private Link is not available in your account, use public CIDR mode with a
restrictive allowlist:

```text
SNOWDAG_POSTGRES_CONNECTIVITY=public_cidr
SNOWDAG_POSTGRES_INGRESS_CIDRS=203.0.113.10/32
```

For a disposable lab, you can intentionally open the policy broadly:

```text
SNOWDAG_POSTGRES_CONNECTIVITY=public_cidr
SNOWDAG_POSTGRES_INGRESS_CIDRS=0.0.0.0/0
SNOWDAG_ALLOW_OPEN_POSTGRES_INGRESS=true
SNOWDAG_POSTGRES_SSLMODE=require
```

Trial accounts can reject external access integrations. In that case
`SNOWDAG_POSTGRES_USE_EAI=false` lets the service spec render, but it does not
make public Postgres reachable from SPCS. Treat it as a diagnostic mode. A
successful deployment still needs Private Link or an external access integration
that allows outbound traffic to the Snowflake Postgres host.

To make that risk explicit, deploy refuses no-EAI mode unless you also set:

```text
SNOWDAG_DIAGNOSTIC_NO_EAI=true
```

`make verify` also refuses to treat diagnostic no-EAI mode as a release pass.

If you already have a Snowflake Postgres instance, set these values instead:

```text
SNOWDAG_POSTGRES_HOST=your-postgres-host.snowflake.app
SNOWDAG_POSTGRES_PORT=5432
SNOWDAG_POSTGRES_DATABASE=airflow_metadata
SNOWDAG_POSTGRES_USER=airflow_metadata
SNOWDAG_POSTGRES_PASSWORD_FILE=.snowdag/postgres_airflow_password
SNOWDAG_POSTGRES_SSLMODE=require
```

> [!IMPORTANT]
> Snowflake Postgres requires SSL. The tutorial path uses `require` because it
> does not mount a root certificate into the Airflow image. Use `verify-full`
> when you have the account root certificate mounted in the container.

## 5. Build the Airflow Image

Run:

```bash
make build
```

The build creates a `linux/amd64` image named `snowdag-airflow:dev`. Snowpark
Container Services requires Linux AMD64 images.

The image contains:

* Airflow.
* Astronomer Cosmos.
* dbt Snowflake.
* Snowpark Python.
* `psycopg2` for the Airflow metadata connection.
* The `snowdbt` project under `/opt/airflow/include/dbt/snowdbt`.
* The DAG under `/opt/airflow/dags`.

## 6. Push the Image to Snowflake

Run:

```bash
make push
```

The script resolves the repository URL from Snowflake, writes a Docker registry
auth entry from your Snowflake CLI connection, tags the local image, and pushes
it.

Note:

If your environment needs a static registry credential, put a Snowflake
Programmatic Access Token file in `.env`:

```text
SNOWFLAKE_REGISTRY_PAT_FILE=programmatic_access_token.txt
```

## 7. Deploy the Service

Run:

```bash
make deploy
```

This writes generated Airflow admin credentials to
`.snowdag/airflow_credentials.env`, writes runtime passwords and keys into
Snowflake Secret objects, renders the service specification with the pushed
image URL, drops any old `SNOWDAG_APP_DB.SERVICES.AIRFLOW` service, and creates
a fresh one.

The Airflow container runs migrations against Snowflake Postgres, creates the
admin user, starts the scheduler and webserver, unpauses the manual DAG, and
triggers one run.

If the service starts but Airflow cannot connect to Postgres, check
[Troubleshooting](troubleshooting.md) before treating a public endpoint as a
successful deployment.

> [!IMPORTANT]
> The deployed service runs one Snowpark Container Services instance. Run
> `make destroy` when you are done to stop the service and remove the demo
> Snowflake objects.

## 8. Verify the Result

Run:

```bash
make verify
```

The verification checks:

* The Snowflake connection.
* The compute pool.
* The Airflow service.
* The service endpoint.
* The Snowflake Postgres metadata posture.
* The pushed image.
* The dbt-created marts in `SNOWDBT_DEV.ANALYTICS`.
* A Snowpark summary success row after the latest deployment.

The script polls until the startup run has created the marts and the Snowpark
summary task has written its success row, or until the verification timeout is
reached.

The default timeout is about 20 minutes. For slower accounts, increase the
polling knobs:

```bash
SNOWDAG_VERIFY_ATTEMPTS=90 SNOWDAG_VERIFY_SLEEP_SECONDS=30 make verify
```

## 9. Open Airflow

Run:

```bash
make service-info
```

This prints the public endpoint URL and the local credential file for the
Airflow web user.

For login and screenshot steps, use [Open Airflow](access-airflow.md).

The most important final result is that these relations exist and return rows:

```text
SNOWDBT_DEV.ANALYTICS.FCT_ORDERS
SNOWDBT_DEV.ANALYTICS.DIM_CUSTOMER
SNOWDBT_DEV.ANALYTICS.FCT_ORDER_ITEMS
```
