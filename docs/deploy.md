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

## 4. Build the Airflow Image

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
* The `snowdbt` project under `/opt/airflow/include/dbt/snowdbt`.
* The DAG under `/opt/airflow/dags`.

## 5. Push the Image to Snowflake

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

## 6. Deploy the Service

Run:

```bash
make deploy
```

This writes generated Airflow admin credentials to
`.snowdag/airflow_credentials.env`, renders the service specification with the
pushed image URL, drops any old `SNOWDAG_APP_DB.SERVICES.AIRFLOW` service, and
creates a fresh one.

The Airflow container initializes its local metadata DB, creates the admin user,
starts the scheduler and webserver, unpauses the manual DAG, and triggers one
run.

> [!IMPORTANT]
> The deployed service runs one Snowpark Container Services instance. Run
> `make destroy` when you are done to stop the service and remove the demo
> Snowflake objects.

## 7. Verify the Result

Run:

```bash
make verify
```

The verification checks:

* The Snowflake connection.
* The compute pool.
* The Airflow service.
* The service endpoint.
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

## 8. Open Airflow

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
