# Snowflake Component Logic

This page shows the Snowflake-side shape for SnowDAG.

> [!IMPORTANT]
> SnowDAG uses managed Snowflake Postgres for Airflow metadata because Airflow
> supports PostgreSQL as a metadata backend and Snowflake Postgres runs managed
> Postgres directly in Snowflake.

## Logic Diagram

```mermaid
flowchart TB
    Local["Local workstation<br/>Snowflake CLI, Docker, make"]

    subgraph Account["Snowflake account"]
        Roles["Account roles<br/>deployer role<br/>SNOWDAG_SERVICE_ROLE<br/>SNOWDAG_VIEWER"]
        Warehouse["Warehouse<br/>SNOWDAG_WH"]
        Pool["Compute pool<br/>SNOWDAG_POOL"]

        subgraph AppDB["SNOWDAG_APP_DB"]
            Images["IMAGES schema<br/>AIRFLOW_REPOSITORY"]
            Services["SERVICES schema<br/>Service object: AIRFLOW"]
            Stages["STAGES schema<br/>SPECS stage"]
            Operations["OPERATIONS schema<br/>DEPLOYMENTS<br/>SNOWPARK_SUMMARIES"]
        end

        subgraph SecurityDB["SNOWDAG_SECURITY_DB"]
            Secrets["SECRETS schema<br/>Snowflake Secret objects<br/>Airflow admin password<br/>Webserver secret key<br/>Fernet key<br/>Postgres URI or password"]
            Network["NETWORKING schema / account network objects<br/>Postgres ingress rule + policy<br/>SPCS egress rule<br/>External access integration"]
        end

        subgraph SPCS["Snowpark Container Services"]
            Airflow["Container: Airflow webserver + scheduler<br/>DAG, dbt, Cosmos, Snowpark"]
            Endpoint["Public endpoint<br/>airflow:8080"]
        end

        subgraph Postgres["Managed Snowflake Postgres<br/>PostgreSQL endpoint on port 5432"]
            PgInstance["Postgres instance<br/>SNOWDAG_AIRFLOW_METADATA<br/>POSTGRES_VERSION = 16"]
            PgDB["Postgres database<br/>airflow metadata tables"]
        end

        subgraph DbtData["dbt target databases"]
            Dev["SNOWDBT_DEV<br/>RAW, SNAPSHOT, ANALYTICS,<br/>DBT_PROJECTS, OPERATIONS"]
            Test["SNOWDBT_TEST"]
            Prod["SNOWDBT_PROD"]
        end

        Sample["SNOWFLAKE_SAMPLE_DATA<br/>TPC-H source data"]
    end

    Local -->|"make bootstrap"| Roles
    Local -->|"make bootstrap"| Warehouse
    Local -->|"make bootstrap"| Pool
    Local -->|"make bootstrap"| AppDB
    Local -->|"make bootstrap"| SecurityDB
    Local -->|"make bootstrap"| DbtData
    Local -->|"Snowflake Postgres setup<br/>or operator-provided instance"| PgInstance

    Local -->|"make push"| Images
    Local -->|"make deploy"| Stages
    Stages --> Services
    Services --> Airflow
    Services --> Endpoint
    Pool --> Services

    Roles -->|"READ on secret objects"| Secrets
    Secrets -->|"mounted or env-injected<br/>without plaintext in git"| Airflow
    Network -->|"allows outbound 5432 from SPCS<br/>and inbound Postgres traffic"| Airflow
    Network --> PgInstance
    Airflow -->|"SQLAlchemy metadata connection<br/>postgresql+psycopg2 + SSL verification"| PgDB
    PgInstance -->|"contains"| PgDB

    Airflow -->|"Snowflake SQL/Snowpark auth<br/>via SPCS OAuth token"| Warehouse
    Airflow -->|"dbt reads TPC-H source"| Sample
    Airflow -->|"dbt writes models"| Dev
    Dev -->|"marts read by snowpark_summary"| Airflow
    Airflow -->|"Snowpark summary task writes proof row"| Operations

    Roles -->|"CREATE SERVICE / endpoint grants"| Services
    Roles -->|"dbt object privileges"| DbtData
    Roles -->|"SELECT / INSERT"| Operations
```

## What Each Area Is For

| Area | Components | Purpose |
| --- | --- | --- |
| Runtime identity | `SNOWDAG_SERVICE_ROLE`, `SNOWDAG_VIEWER` | Run the service and grant endpoint access without sharing admin credentials. |
| Compute | `SNOWDAG_POOL`, `SNOWDAG_WH` | Run the Airflow container and execute Snowflake SQL/dbt/Snowpark work. |
| Application database | `SNOWDAG_APP_DB` | Own service objects, image repository, specs, and operational proof tables. |
| Security database | `SNOWDAG_SECURITY_DB` | Keep Snowflake Secret objects and network rules separate from runtime cleanup. |
| Snowpark Container Services | `SNOWDAG_APP_DB.SERVICES.AIRFLOW` | Host the Airflow webserver, scheduler, DAG, dbt, Cosmos, and Snowpark code. |
| Airflow metadata | `SNOWDAG_AIRFLOW_METADATA` Snowflake Postgres 16 instance | Persist Airflow metadata outside the container filesystem using Airflow-supported PostgreSQL. |
| dbt outputs | `SNOWDBT_DEV`, `SNOWDBT_TEST`, `SNOWDBT_PROD` | Hold the vendored `snowdbt` project outputs by target. |
| Evidence tables | `SNOWDAG_APP_DB.OPERATIONS.DEPLOYMENTS`, `SNOWPARK_SUMMARIES` | Prove which image deployed and whether the Snowpark summary task completed. |
| Networking | `SNOWDAG_SECURITY_DB.NETWORKING`, Postgres ingress policy, SPCS egress rule, external access integration | Let Airflow reach the Snowflake Postgres endpoint through Private Link or restrictive rules; open `0.0.0.0/0` is a deliberate lab exception. |

## Creation Flow

1. `make bootstrap` creates Snowflake roles, the warehouse, compute pool, app
   database, image repository, spec stage, operations tables, and dbt target
   databases.
2. The Snowflake Postgres setup creates or validates a managed Postgres instance
   with `POSTGRES_VERSION = 16`, an explicit size, explicit storage, SSL, and a
   restrictive network policy. Airflow 2.10.5 supports PostgreSQL 12-16, while
   Snowflake Postgres offers newer versions too, so version 16 is the safe
   target until Airflow is upgraded.
3. The Postgres setup saves generated credentials immediately and writes the
   deployable Airflow metadata connection settings. When the admin connection is
   reachable, it creates the dedicated `airflow_metadata` database and user. In
   Private Link-only mode, it can use the Snowflake-generated application
   credential and default `postgres` database. Snowflake Postgres creation
   credentials are not retrievable later.
4. The networking setup allows SPCS egress to the Snowflake Postgres host on
   port 5432 and allows the Postgres instance to accept that traffic. Use
   Private Link or restrictive CIDRs for production. `0.0.0.0/0` is supported
   only as an explicit disposable lab mode.
5. If the public-host path is used, the Airflow service still needs an external
   access integration. Rendering a service without EAI is useful for diagnosis
   on limited accounts, but it is not a production connectivity design.
6. `make push` publishes the Airflow image into the Snowflake image repository.
7. `make deploy` renders the service spec, points Airflow at Snowflake Postgres,
   creates or replaces the Airflow service, and grants endpoint access.
8. The Airflow container runs `airflow db migrate` against Snowflake Postgres,
   starts the scheduler/webserver, unpauses the DAG, and triggers one run.
9. `make verify` should prove both sides:
   Airflow is using PostgreSQL metadata, and the dbt/Snowpark data path produced
   Snowflake rows.

## Lifecycle Ownership

| Component | Created by | Owned by | Used by | Destroy behavior |
| --- | --- | --- | --- | --- |
| `SNOWDAG_APP_DB` objects | `make bootstrap` | SnowDAG deployer/service roles | Deploy, service runtime, verification | Safe for `make destroy` to drop in a disposable demo. |
| `SNOWDAG_POOL` and `SNOWDAG_WH` | `make bootstrap` | SnowDAG deployer/service roles | SPCS runtime and Snowflake SQL/dbt/Snowpark work | Safe for `make destroy` to drop when the demo is finished. |
| `SNOWDAG_AIRFLOW_METADATA` | Snowflake Postgres setup | SnowDAG-owned Postgres admin or operator-provided owner | Airflow metadata only | Do not drop in ordinary runtime cleanup. Drop only with an explicit metadata-destroy flow. |
| Postgres credentials and Airflow keys | Secret setup | SnowDAG deployer/security owner | Airflow service startup and metadata encryption | Rotate deliberately. Losing the Fernet key can make encrypted Airflow connections/variables unreadable. |
| `SNOWDBT_*` databases | `make bootstrap` | SnowDAG service role for this demo | dbt model outputs and Snowpark summary input | Safe for demo `make destroy`; not safe if reused outside the demo. |

## Verification Evidence

The diagram is not proven by a green Airflow screenshot alone.

`make verify` automates these checks:

* `airflow config get-value database sql_alchemy_conn` returns a
  `postgresql+psycopg2://` URL and does not contain `sqlite`.
* `airflow db check` succeeds from the running Airflow container.
* The existing Snowflake data checks still pass: dbt marts exist and
  `SNOWDAG_APP_DB.OPERATIONS.SNOWPARK_SUMMARIES` has a post-deploy row.

Manual release checks should also cover:

* Snowflake Postgres contains Airflow metadata tables such as `dag`, `dag_run`,
  `task_instance`, and `alembic_version`.
* A DAG run survives an Airflow service recreate, proving metadata is not tied
  to the container filesystem.
* `SHOW POSTGRES INSTANCES` or `DESCRIBE POSTGRES INSTANCE` confirms the
  managed Snowflake Postgres instance, with credentials redacted.
* SPCS can reach the Postgres endpoint. A local `psql` success only proves
  ingress from your workstation; it does not prove container egress.
* Screenshots can support the review, but `make verify` must carry the data and
  architecture proof.

## Destroy Semantics

Runtime cleanup and metadata cleanup are different operations:

* Runtime cleanup may drop the Airflow service, endpoint grants, compute pool,
  warehouse, app database, image repository, and dbt demo databases.
* Metadata cleanup may drop `SNOWDAG_AIRFLOW_METADATA`. That should require an
  explicit command or confirmation because it deletes Airflow history.
* If the operator provides a shared Snowflake Postgres instance, SnowDAG must
  never drop it. It should only remove the SnowDAG-owned database/user/schema if
  the operator asks for that cleanup.
* `make destroy-metadata` drops the external access integration before deleting
  security objects, and it requires either the SnowDAG-managed metadata marker or
  an exact `SNOWDAG_DESTROY_METADATA_CONFIRM` value before dropping Postgres.

## Release Gates

The Snowflake Postgres architecture is not ready until:

* The Airflow image no longer defaults to SQLite.
* The service spec injects the managed Postgres connection through Snowflake
  Secret objects or an approved secret store.
* The Postgres driver is installed in the Airflow image.
* SSL is enforced, preferably with certificate verification.
* SPCS-to-Postgres connectivity is proven through Private Link or a working
  external access integration. Trial-account no-EAI mode is not a release gate.
* The executor posture is documented. SnowDAG uses `LocalExecutor` because the
  metadata backend is PostgreSQL, not SQLite.
* `make verify` fails if Airflow is still using SQLite.
* Destroy behavior cannot accidentally delete a shared managed Postgres
  instance.

## Boundary

Snowflake Postgres is still Postgres. Airflow should connect to it with a normal
PostgreSQL SQLAlchemy URL such as
`postgresql+psycopg2://...?...sslmode=verify-full&sslrootcert=/path/to/ca.crt`.
`sslmode=require` is the minimum Snowflake Postgres requirement, but certificate
verification is the safer target for this architecture.

The regular Snowflake SQL engine remains the warehouse-backed data platform for
dbt and Snowpark work; it is not the Airflow metadata database.
