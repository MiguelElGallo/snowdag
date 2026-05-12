# Troubleshooting

Use the symptom that matches what you see.

## `make check` Cannot Connect to Snowflake

Run:

```bash
source .env
snow sql -c "$SNOWFLAKE_CONNECTION" -q "SELECT CURRENT_ACCOUNT(), CURRENT_USER(), CURRENT_ROLE()"
```

If this fails, fix the Snowflake CLI connection before running any deployment
commands.

## Image Push Fails

First create the image repository:

```bash
make bootstrap
```

Then try the push again:

```bash
make push
```

The push script normally writes Docker auth from the Snowflake CLI connection.
If your environment needs a static registry credential, set a Programmatic
Access Token file:

```text
SNOWFLAKE_REGISTRY_PAT_FILE=programmatic_access_token.txt
```

The token user needs write access to:

```text
SNOWDAG_APP_DB.IMAGES.AIRFLOW_REPOSITORY
```

## Service Stays Pending

Check the service:

```bash
source .env
snow sql -c "$SNOWFLAKE_CONNECTION" -q "SHOW SERVICES LIKE 'AIRFLOW' IN SCHEMA SNOWDAG_APP_DB.SERVICES"
```

Then check service containers:

```bash
snow sql -c "$SNOWFLAKE_CONNECTION" -q "SHOW SERVICE CONTAINERS IN SERVICE SNOWDAG_APP_DB.SERVICES.AIRFLOW"
```

The common causes are a missing image tag, a bad image platform, or not enough
privilege for the service role to read the image repository.

If the message says there are not enough memory resources, wait for an old
replacement service to terminate and check again. The demo uses the
`CPU_X64_XS` pool by default.

## Deploy Stops Before Creating the Service

If `make deploy` says `SNOWDAG_POSTGRES_HOST` or another
`SNOWDAG_POSTGRES_*` value is missing, the Airflow metadata database is not
configured yet.

Run:

```bash
make postgres-bootstrap
```

Or provide an existing Snowflake Postgres instance in `.env`:

```text
SNOWDAG_POSTGRES_HOST=your-postgres-host.snowflake.app
SNOWDAG_POSTGRES_PASSWORD_FILE=.snowdag/postgres_airflow_password
```

The script intentionally refuses to fall back to SQLite.

## Airflow Cannot Connect to Postgres

Check the service logs:

```bash
source .env
snow spcs service logs SNOWDAG_APP_DB.SERVICES.AIRFLOW --container-name airflow --instance-id 0 --num-lines 300 -c "$SNOWFLAKE_CONNECTION"
```

Useful signals:

* `Refusing to start: Airflow metadata is configured for SQLite` means an old
  service spec or image is still running.
* `External access is not supported for trial accounts` means the account cannot
  create the external access integration needed for the public-host path. Use an
  account that supports EAI, use Private Link, or treat
  `SNOWDAG_POSTGRES_USE_EAI=false` plus `SNOWDAG_DIAGNOSTIC_NO_EAI=true` as
  diagnostic only.
* `Diagnostic no-EAI mode is not a release verification path` means `make verify`
  is correctly refusing to mark that diagnostic deployment as successful.
* `could not translate host name ... to address` means the container could not
  resolve the Postgres host. A local `psql` success does not prove SPCS DNS or
  outbound TCP access.
* `could not connect to server` usually means the Snowflake Postgres network
  policy does not allow the SPCS egress path.
* SSL errors mean `SNOWDAG_POSTGRES_SSLMODE` or the root certificate path needs
  to match the Snowflake Postgres certificate setup.

If you intentionally opened the Postgres ingress policy with `0.0.0.0/0`, clean
it up when the lab is done:

```bash
make destroy-metadata
```

## DAG Import Fails

The DAG imports Cosmos, dbt, and Snowpark Python. Rebuild and redeploy the image
after changing `docker/airflow/requirements.txt`:

```bash
make build
make push
make deploy
```

## Airflow Login

Print the service URL and login file:

```bash
make service-info
```

`make deploy` writes the generated Airflow admin credentials to:

```text
.snowdag/airflow_credentials.env
```

Snowflake endpoint privileges control who can reach the public endpoint, but the
Airflow user is still a demo admin user for this tutorial shape.

If browser SSO or MFA blocks headless screenshot capture, run:

```bash
SNOWDAG_SCREENSHOT_HEADED=1 make screenshots
```

## dbt Cannot Connect to Snowflake

The dbt wrapper expects this file inside the SPCS container:

```text
/snowflake/session/token
```

The profile reads the token from `SNOWFLAKE_OAUTH_TOKEN`, which is set by the
wrapper before dbt starts.

Cosmos must use subprocess invocation for this wrapper to run. The included DAG
already sets that mode.

If you run dbt locally, you must provide your own OAuth token and Snowflake host:

```bash
export SNOWFLAKE_ACCOUNT=...
export SNOWFLAKE_HOST=...
export SNOWFLAKE_OAUTH_TOKEN=...
```

## dbt Fails with Permission Errors

Run bootstrap again:

```bash
make bootstrap
```

The service role needs access to Snowflake sample data and create privileges in:

```text
SNOWDBT_DEV.RAW
SNOWDBT_DEV.SNAPSHOT
SNOWDBT_DEV.ANALYTICS
```

If the error says an object already exists but the role has no privileges on it,
run `make bootstrap` again. Bootstrap repairs ownership of existing dbt tables
and views.

## Verify Sees dbt Rows but Not the Snowpark Summary

Check the Airflow service logs:

```bash
source .env
snow spcs service logs SNOWDAG_APP_DB.SERVICES.AIRFLOW --container-name airflow --instance-id 0 --num-lines 300 -c "$SNOWFLAKE_CONNECTION"
```

The `snowpark_summary` task writes to:

```text
SNOWDAG_APP_DB.OPERATIONS.SNOWPARK_SUMMARIES
```

If dbt succeeded but this table has no post-deploy row, rebuild and redeploy the
image so the current DAG code is running.

## Destroy Fails Because Objects Are in Use

Drop the service first:

```bash
source .env
snow sql -c "$SNOWFLAKE_CONNECTION" -q "DROP SERVICE IF EXISTS SNOWDAG_APP_DB.SERVICES.AIRFLOW"
```

Then run:

```bash
make destroy
```
