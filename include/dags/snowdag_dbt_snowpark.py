from __future__ import annotations

import os
from datetime import datetime
from pathlib import Path
from typing import Any

from airflow.decorators import dag, task
from airflow.operators.empty import EmptyOperator
from airflow.operators.python import get_current_context
from cosmos import DbtTaskGroup, ExecutionConfig, ProfileConfig, ProjectConfig, RenderConfig
from cosmos.constants import InvocationMode, LoadMode, TestBehavior
from snowflake.snowpark import Session


DBT_PROJECT_PATH = Path(os.environ.get("SNOWDAG_DBT_PROJECT_PATH", "/opt/airflow/include/dbt/snowdbt"))
DBT_TARGET = os.environ.get("SNOWDAG_DBT_TARGET", "dev")
DBT_EXECUTABLE = os.environ.get("SNOWDAG_DBT_EXECUTABLE", "/usr/local/bin/dbt-with-spcs-token")


def _spcs_login_token() -> str:
    token_file = Path(os.environ.get("SNOWFLAKE_TOKEN_FILE", "/snowflake/session/token"))
    if not token_file.exists():
        raise RuntimeError(f"Snowflake SPCS OAuth token file not found: {token_file}")
    return token_file.read_text(encoding="utf-8").strip()


def _snowpark_session() -> Session:
    return Session.builder.configs(
        {
            "host": os.environ["SNOWFLAKE_HOST"],
            "account": os.environ["SNOWFLAKE_ACCOUNT"],
            "token": _spcs_login_token(),
            "authenticator": "oauth",
            "warehouse": os.environ.get("SNOWDAG_QUERY_WAREHOUSE", "SNOWDAG_WH"),
            "database": os.environ.get("SNOWDBT_DEV_DATABASE", "SNOWDBT_DEV"),
            "schema": "ANALYTICS",
            "role": os.environ.get("SNOWDAG_SERVICE_ROLE", "SNOWDAG_SERVICE_ROLE"),
        }
    ).create()


@dag(
    dag_id="snowdag_dbt_snowpark",
    start_date=datetime(2026, 1, 1),
    schedule=None,
    catchup=False,
    tags=["snowdag", "snowflake", "dbt", "snowpark"],
)
def snowdag_dbt_snowpark() -> None:
    start = EmptyOperator(task_id="start")

    run_snowdbt = DbtTaskGroup(
        group_id="snowdbt_build",
        project_config=ProjectConfig(
            dbt_project_path=DBT_PROJECT_PATH,
            manifest_path=DBT_PROJECT_PATH / "target" / "manifest.json",
        ),
        profile_config=ProfileConfig(
            profile_name="snowdbt_demo",
            target_name=DBT_TARGET,
            profiles_yml_filepath=DBT_PROJECT_PATH / "profiles.yml",
        ),
        execution_config=ExecutionConfig(
            dbt_executable_path=DBT_EXECUTABLE,
            invocation_mode=InvocationMode.SUBPROCESS,
        ),
        render_config=RenderConfig(
            load_method=LoadMode.DBT_MANIFEST,
            test_behavior=TestBehavior.AFTER_ALL,
        ),
        operator_args={"install_deps": False},
    )

    @task(task_id="snowpark_summary")
    def snowpark_summary() -> dict[str, Any]:
        sql = """
            SELECT
              (SELECT COUNT(*) FROM FCT_ORDERS) AS order_count,
              (SELECT COUNT(*) FROM DIM_CUSTOMER) AS customer_count,
              (SELECT COUNT(*) FROM FCT_ORDER_ITEMS) AS order_item_count
        """
        session = _snowpark_session()
        try:
            session.sql("ALTER SESSION SET QUERY_TAG = 'snowdag_snowpark_summary'").collect()
            rows = session.sql(sql).collect()

            if not rows:
                raise RuntimeError("Snowpark returned no summary row.")

            row = rows[0]
            counts = {
                "order_count": int(row[0]),
                "customer_count": int(row[1]),
                "order_item_count": int(row[2]),
            }
            session.sql(
                """
                INSERT INTO SNOWDAG_APP_DB.OPERATIONS.SNOWPARK_SUMMARIES
                  (RECORDED_AT, DAG_RUN_ID, ORDER_COUNT, CUSTOMER_COUNT, ORDER_ITEM_COUNT)
                SELECT CURRENT_TIMESTAMP(), ?, ?, ?, ?
                """,
                params=[
                    get_current_context()["run_id"],
                    counts["order_count"],
                    counts["customer_count"],
                    counts["order_item_count"],
                ],
            ).collect()
            return counts
        finally:
            session.close()

    finish = EmptyOperator(task_id="finish")
    start >> run_snowdbt >> snowpark_summary() >> finish


snowdag_dbt_snowpark()
