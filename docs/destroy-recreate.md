# Destroy and Recreate

You can treat destroy and recreate as a normal part of the workflow.

## Destroy Everything

Run:

```bash
make destroy
```

This drops:

* The Airflow service.
* The compute pool.
* The application database.
* The `SNOWDBT_*` databases.
* The warehouse.
* The SnowDAG roles.

Warning:

This deletes the dbt output databases created by this demo:

```text
SNOWDBT_DEV
SNOWDBT_TEST
SNOWDBT_PROD
```

The scripts intentionally manage the fixed `SNOWDAG_*` and `SNOWDBT_*` demo
object names. Edit the SQL scripts first if you want to use different names.

`make destroy` does not drop the managed Snowflake Postgres metadata instance or
`SNOWDAG_SECURITY_DB`. That is deliberate: Airflow run history, Fernet keys, and
metadata passwords should survive a routine runtime rebuild.

To remove metadata too, run:

```bash
make destroy-metadata
```

That is the real clean slate. Use it only when you are done with the metadata or
when the instance was created only for this tutorial. If the local metadata env
does not mark the Postgres instance as SnowDAG-managed, the script refuses to
drop it unless you confirm the exact instance name:

```bash
SNOWDAG_DESTROY_METADATA_CONFIRM=SNOWDAG_AIRFLOW_METADATA make destroy-metadata
```

## Recreate Everything

Run:

```bash
make recreate
```

`make recreate` starts with `make destroy`.

This runs the runtime path:

```text
destroy -> bootstrap -> postgres-bootstrap, when needed -> build -> push -> deploy -> verify
```

That path preserves Snowflake Postgres metadata. If
`.snowdag/postgres_airflow.env` is missing, or equivalent `.env` metadata
settings are missing, the script runs `make postgres-bootstrap` before the image
build. If you ran `make destroy-metadata`, recreate provisions metadata again.

For a real clean slate, use this sequence:

```bash
make destroy
make destroy-metadata
make bootstrap
make postgres-bootstrap
make build
make push
make deploy
make verify
```

Verification waits for the Airflow startup run to finish building the dbt marts
and for the Snowpark summary task to write its success row, so this step can take several
minutes after the service becomes ready.

The recreate path is the main confidence check. It proves the repo can move from
a clean Snowflake state to a running Airflow/dbt/Snowpark service without manual
Snowflake console steps.

## Re-run Only Part of the Flow

If you only changed Python DAG code or dbt files, run:

```bash
make build
make push
make deploy
make verify
```

If you only changed SQL bootstrap objects, run:

```bash
make bootstrap
make deploy
make verify
```
