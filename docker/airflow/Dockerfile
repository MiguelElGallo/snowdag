FROM apache/airflow:2.10.5-python3.11

USER root
COPY docker/airflow/entrypoint.sh /usr/local/bin/snowdag-entrypoint
COPY docker/airflow/dbt-with-spcs-token /usr/local/bin/dbt-with-spcs-token
RUN chmod +x /usr/local/bin/snowdag-entrypoint /usr/local/bin/dbt-with-spcs-token

USER airflow
COPY docker/airflow/requirements.txt /tmp/snowdag-requirements.txt
ARG AIRFLOW_VERSION=2.10.5
ARG PYTHON_MAJOR_MINOR=3.11
RUN CONSTRAINT_URL="https://raw.githubusercontent.com/apache/airflow/constraints-${AIRFLOW_VERSION}/constraints-${PYTHON_MAJOR_MINOR}.txt" && \
    pip install --no-cache-dir --constraint "$CONSTRAINT_URL" psycopg2-binary==2.9.10 && \
    pip install --no-cache-dir -r /tmp/snowdag-requirements.txt

COPY --chown=airflow:root include/dags /opt/airflow/dags
COPY --chown=airflow:root include/dbt /opt/airflow/include/dbt
RUN SNOWFLAKE_ACCOUNT=dummy \
    SNOWFLAKE_HOST=dummy.snowflakecomputing.com \
    SNOWFLAKE_USER=AIRFLOW \
    SNOWFLAKE_OAUTH_TOKEN=dummy \
    dbt parse \
      --project-dir /opt/airflow/include/dbt/snowdbt \
      --profiles-dir /opt/airflow/include/dbt/snowdbt \
      --profile snowdbt_demo \
      --target dev

ENV AIRFLOW_HOME=/opt/airflow \
    AIRFLOW__CORE__LOAD_EXAMPLES=False \
    AIRFLOW__CORE__DAGS_ARE_PAUSED_AT_CREATION=False \
    AIRFLOW__CORE__EXECUTOR=LocalExecutor \
    AIRFLOW__DATABASE__SQL_ALCHEMY_POOL_PRE_PING=True \
    AIRFLOW__DATABASE__SQL_ALCHEMY_POOL_RECYCLE=180 \
    AIRFLOW__DATABASE__SQL_ALCHEMY_POOL_SIZE=5 \
    AIRFLOW__DATABASE__SQL_ALCHEMY_MAX_OVERFLOW=10 \
    AIRFLOW__API__AUTH_BACKENDS=airflow.api.auth.backend.basic_auth,airflow.api.auth.backend.session \
    SNOWDAG_DBT_PROJECT_PATH=/opt/airflow/include/dbt/snowdbt \
    SNOWDAG_DBT_EXECUTABLE=/usr/local/bin/dbt-with-spcs-token

EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/snowdag-entrypoint"]
