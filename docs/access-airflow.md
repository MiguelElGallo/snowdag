# Open Airflow

After `make deploy`, you have three things:

* A public Snowpark Container Services endpoint.
* A generated Airflow web user.
* A Snowflake role that can open the service endpoint.

Use them together to open the DAG UI and capture evidence for a PR.

## The Path

```mermaid
flowchart LR
    Deploy["make deploy"] --> Creds[".snowdag/airflow_credentials.env"]
    Deploy --> Endpoints["SHOW ENDPOINTS"]
    Endpoints --> URL["public ingress_url"]
    Creds --> Login["Airflow login"]
    URL --> Login
    Login --> Shots["DAG screenshots"]
```

## Get Service URLs

Run:

```bash
make service-info
```

This lists every service in `SNOWDAG_APP_DB.SERVICES` and every public endpoint
for each service.

Today, the repo deploys one service:

```text
SNOWDAG_APP_DB.SERVICES.AIRFLOW
```

If you add another public service later, for example a plugin UI service, it
appears in the same output.

> [!NOTE]
> Snowflake exposes the browser URL as the `ingress_url` column from
> `SHOW ENDPOINTS IN SERVICE ...`.

`make service-info` queries with `SNOWDAG_SERVICE_ROLE`, so it does not depend
on your Snowflake CLI connection's default role.

## Grant Viewer Access

The bootstrap flow grants `SNOWDAG_VIEWER` to the user who runs it.
That role has the database and service-schema usage needed to open the public
endpoint.

For another reviewer, grant that role:

```bash
source .env
snow sql -c "$SNOWFLAKE_CONNECTION" -q "GRANT ROLE SNOWDAG_VIEWER TO USER <reviewer_user>"
```

Or grant the endpoint service role to an existing Snowflake role:

```bash
source .env
snow sql -c "$SNOWFLAKE_CONNECTION" -q "GRANT USAGE ON DATABASE SNOWDAG_APP_DB TO ROLE <reviewer_role>"
snow sql -c "$SNOWFLAKE_CONNECTION" -q "GRANT USAGE ON SCHEMA SNOWDAG_APP_DB.SERVICES TO ROLE <reviewer_role>"
snow sql -c "$SNOWFLAKE_CONNECTION" -q "GRANT SERVICE ROLE SNOWDAG_APP_DB.SERVICES.AIRFLOW!ALL_ENDPOINTS_USAGE TO ROLE <reviewer_role>"
```

## Get the Login

`make deploy` creates the Airflow admin user and writes its credentials here:

```text
.snowdag/airflow_credentials.env
```

Show the username:

```bash
source .snowdag/airflow_credentials.env
printf '%s\n' "$AIRFLOW_ADMIN_USERNAME"
```

Show the password when you need to paste it into the Airflow login form:

```bash
source .snowdag/airflow_credentials.env
printf '%s\n' "$AIRFLOW_ADMIN_PASSWORD"
```

> [!IMPORTANT]
> `.snowdag/` is ignored by git. Do not paste the generated password into docs,
> commits, issues, or PR comments. The file also contains the Airflow webserver
> secret key.

## Set a Password

The default is a generated password.

For a demo, you can set your own local password before deploy:

```bash
export AIRFLOW_ADMIN_PASSWORD='choose-a-local-demo-password'
make deploy
```

Deploy stores that value in a Snowflake Secret object and the service reads it
from the secret at startup. The generated credential file is updated with the
same value so `make screenshots` can log in.

Use a URL-safe password for demos. Generated values are safest because they work
cleanly in local shell files, Snowflake Secrets, and the screenshot helper.

## Log In

Open the Airflow URL from `make service-info`.

Snowflake may ask you to sign in before it sends you to Airflow. After that,
log in with:

```text
username: value of AIRFLOW_ADMIN_USERNAME
password: value of AIRFLOW_ADMIN_PASSWORD
```

You should see the `snowdag_dbt_snowpark` DAG.

## Capture Screenshots

First verify the deployment:

```bash
make verify
```

The screenshot helper uses Playwright. Install it locally first:

```bash
npm install --no-save playwright
npx playwright install chromium
```

Then capture Airflow screenshots:

```bash
make screenshots
```

The screenshots are written to:

```text
.snowdag/screenshots/
```

The script captures:

* `airflow-dags.png`: the Airflow DAGs page.
* `airflow-snowdag-grid.png`: the `snowdag_dbt_snowpark` Grid view.
* `airflow-snowdag-graph.png`: the `snowdag_dbt_snowpark` Graph view.

For larger screenshots:

```bash
SNOWDAG_SCREENSHOT_WIDTH=1920 SNOWDAG_SCREENSHOT_HEIGHT=1200 make screenshots
```

If your Snowflake account uses browser SSO or MFA, run the screenshot flow in a
visible browser:

```bash
SNOWDAG_SCREENSHOT_HEADED=1 make screenshots
```

Complete the Snowflake sign-in in the browser. The script waits for the Airflow
login form, logs in with the generated web user, and saves the screenshots.
Headless capture cannot complete that Snowflake endpoint sign-in by itself; in
that case it exits before saving screenshots so you do not attach a misleading
login-page image to a PR.

## What Good Looks Like

Use these screenshots in PRs:

* DAGs list: `snowdag_dbt_snowpark` is present and not paused.
* Grid view: the latest run has completed tasks.
* Graph view: the expected task chain is visible.

That gives reviewers useful evidence without asking them to open your Snowflake
account.

Example DAGs page:

![Airflow DAGs page showing snowdag_dbt_snowpark](assets/airflow-dags-1920.png)

Airflow should not show SQLite or SequentialExecutor warnings. If it does, the
service is not using the Snowflake Postgres metadata path and the deployment
should be treated as failed.

Example Grid view:

![Airflow Grid view showing a successful snowdag run](assets/airflow-grid-1920.png)

## Stop Spending

The deployed service runs with one Snowpark Container Services instance. The
compute pool and warehouse can auto-resume while the demo exists.

When you are done:

```bash
make destroy
```

This drops the Airflow service, compute pool, warehouse, app database, roles,
and `SNOWDBT_*` demo databases. It intentionally keeps Snowflake Postgres
metadata and Snowflake Secret objects so you can rebuild the service without
losing Airflow history.
