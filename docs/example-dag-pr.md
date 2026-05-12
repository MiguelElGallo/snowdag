# Example DAG PR

This page shows the shape of a small DAG change.

The example adds one check between dbt and the Snowpark summary.

## Start Small

The current DAG ends like this:

```python
finish = EmptyOperator(task_id="finish")
start >> run_snowdbt >> snowpark_summary() >> finish
```

That gives this path:

```text
start -> snowdbt_build -> snowpark_summary -> finish
```

## Add One Task

Edit:

```text
include/dags/snowdag_dbt_snowpark.py
```

Add a task that checks the dbt marts have rows before the summary task records
its result. Place it in the DAG module next to the existing `snowpark_summary`
task so it can reuse `_snowpark_session()`:

```python
@task(task_id="snowpark_row_check")
def snowpark_row_check() -> dict[str, int]:
    session = _snowpark_session()
    try:
        rows = session.sql(
            """
            SELECT
              (SELECT COUNT(*) FROM FCT_ORDERS) AS order_count,
              (SELECT COUNT(*) FROM DIM_CUSTOMER) AS customer_count,
              (SELECT COUNT(*) FROM FCT_ORDER_ITEMS) AS order_item_count
            """
        ).collect()
        counts = {
            "order_count": int(rows[0][0]),
            "customer_count": int(rows[0][1]),
            "order_item_count": int(rows[0][2]),
        }
        if min(counts.values()) <= 0:
            raise RuntimeError(f"Expected non-empty marts, got {counts}")
        return counts
    finally:
        session.close()
```

This example is intentionally small. It reuses `_snowpark_session()` and checks
only the marts that `make verify` already cares about.

## Wire It In

Change the dependency chain to name each task result:

```python
row_check = snowpark_row_check()
summary = snowpark_summary()

start >> run_snowdbt >> row_check >> summary >> finish
```

As a small PR diff, it should look like this:

```diff
diff --git a/include/dags/snowdag_dbt_snowpark.py b/include/dags/snowdag_dbt_snowpark.py
@@
+    row_check = snowpark_row_check()
     summary = snowpark_summary()

-    start >> run_snowdbt >> summary >> finish
+    start >> run_snowdbt >> row_check >> summary >> finish
```

The new path is:

```mermaid
flowchart LR
    Start["start"] --> DBT["snowdbt_build"]
    DBT --> Check["snowpark_row_check"]
    Check --> Summary["snowpark_summary"]
    Summary --> Finish["finish"]
```

## Validate

For a Python DAG or dbt change, rebuild and redeploy the image:

```bash
make check
make build
make push
make deploy
make verify
```

Why all five?

* `make check` proves local tools and Snowflake CLI access work.
* `make build` bakes the changed DAG into the Airflow image.
* `make push` sends that image to Snowflake.
* `make deploy` replaces the Airflow service and triggers one DAG run.
* `make verify` waits for the dbt marts and Snowpark summary row.

This demo validates the `dev` dbt target. If you change `SNOWDAG_DBT_TARGET`,
update the Snowpark summary and verification SQL in the same PR.

If the change touches Airflow startup, metadata settings, service specs, or
networking, include `make postgres-bootstrap` in the validation notes and say
whether the run used Private Link, restrictive public CIDR, or temporary open
lab ingress.

> [!TIP]
> `make recreate` is the full clean confidence check. It destroys and recreates
> the demo objects, so use it when you want a fresh Snowflake state.

For docs-only changes, use the lighter path:

```bash
make docs-check
```

Mark runtime checks as not applicable in the PR and say why.

## Capture Evidence

Open Airflow and capture screenshots:

```bash
make service-info
make screenshots
```

Attach the Graph or Grid screenshot to the PR when it helps the reviewer.

Also paste the row-count output from `make verify`. Screenshots show the DAG
shape; `make verify` proves the Snowflake marts and summary row are non-empty.

## Open the PR

Example title:

```text
Add Snowpark row-count check to snowdag DAG
```

Example body:

```md
## What Changed

Adds a `snowpark_row_check` task between `snowdbt_build` and
`snowpark_summary`.

## Why

The DAG now fails earlier if the expected dbt marts exist but are empty.

## Validation

- [x] `make check`
- [x] `make build`
- [x] `make push`
- [x] `make deploy`
- [x] `make verify`
- Row counts from `make verify`: FCT_ORDERS, DIM_CUSTOMER, FCT_ORDER_ITEMS all > 0
- Postgres connectivity mode: Private Link
- No-EAI diagnostic mode: not used
- Open `0.0.0.0/0` ingress: not used

## Snowflake Impact

Rebuilds and redeploys the Airflow image, replaces
`SNOWDAG_APP_DB.SERVICES.AIRFLOW`, and runs the startup DAG once.

Airflow metadata remains in Snowflake Postgres. This PR does not drop
`SNOWDAG_AIRFLOW_METADATA` or `SNOWDAG_SECURITY_DB`.

## Evidence

- Airflow Grid screenshot:
- Airflow Graph screenshot:
- Metadata check: service logs include `Airflow metadata database: PostgreSQL`
```

Keep the PR small. The best reviewer experience is one DAG behavior change, one
validation path, and one clear screenshot.
