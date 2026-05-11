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

## Recreate Everything

Run:

```bash
make recreate
```

`make recreate` starts with `make destroy`.

This runs:

```text
destroy -> bootstrap -> build -> push -> deploy -> verify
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
