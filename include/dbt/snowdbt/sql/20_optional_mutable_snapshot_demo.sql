SET demo_role = 'SNOWDBT_DEVELOPER';
SET demo_database = 'SNOWDBT_DEV';
SET demo_warehouse = 'SNOWDBT_DEV_WH';
SET demo_source_schema = 'DEMO_SOURCE';
SET demo_schema_suffix = 'MUTABLE_DEMO';
SET source_database = 'SNOWFLAKE_SAMPLE_DATA';
SET source_schema = 'TPCH_SF1';
SET order_date_floor = '1998-07-01';
SET order_limit = 1000;
SET apply_mutations = FALSE;

SET demo_source_schema_fqn = $demo_database || '.' || $demo_source_schema;
SET demo_customer_fqn = $demo_source_schema_fqn || '.CUSTOMER';
SET demo_orders_fqn = $demo_source_schema_fqn || '.ORDERS';
SET demo_lineitem_fqn = $demo_source_schema_fqn || '.LINEITEM';
SET source_customer_fqn = $source_database || '.' || $source_schema || '.CUSTOMER';
SET source_orders_fqn = $source_database || '.' || $source_schema || '.ORDERS';
SET source_lineitem_fqn = $source_database || '.' || $source_schema || '.LINEITEM';
SET raw_schema_fqn = $demo_database || '.RAW_' || $demo_schema_suffix;
SET snapshot_schema_fqn = $demo_database || '.SNAPSHOT_' || $demo_schema_suffix;
SET analytics_schema_fqn = $demo_database || '.ANALYTICS_' || $demo_schema_suffix;

-- Optional mutable source for proving dbt snapshot versioning.
-- Run once with apply_mutations = FALSE, run dbt snapshot/build with the vars
-- below, change apply_mutations to TRUE, run this script again, and run dbt
-- snapshot/build again. The second dbt run should create historical rows with
-- DBT_VALID_TO populated.
USE ROLE IDENTIFIER($demo_role);
USE WAREHOUSE IDENTIFIER($demo_warehouse);
USE DATABASE IDENTIFIER($demo_database);

CREATE SCHEMA IF NOT EXISTS IDENTIFIER($demo_source_schema_fqn);
CREATE SCHEMA IF NOT EXISTS IDENTIFIER($raw_schema_fqn);
CREATE SCHEMA IF NOT EXISTS IDENTIFIER($snapshot_schema_fqn);
CREATE SCHEMA IF NOT EXISTS IDENTIFIER($analytics_schema_fqn);

CREATE OR REPLACE TEMPORARY TABLE SELECTED_DEMO_ORDERS AS
SELECT O_ORDERKEY
FROM IDENTIFIER($source_orders_fqn)
WHERE O_ORDERDATE >= TO_DATE($order_date_floor)
QUALIFY ROW_NUMBER() OVER (ORDER BY O_ORDERKEY) <= $order_limit;

CREATE OR REPLACE TABLE IDENTIFIER($demo_orders_fqn) AS
SELECT orders.*
FROM IDENTIFIER($source_orders_fqn) AS orders
INNER JOIN SELECTED_DEMO_ORDERS AS selected
  ON orders.O_ORDERKEY = selected.O_ORDERKEY;

CREATE OR REPLACE TABLE IDENTIFIER($demo_lineitem_fqn) AS
SELECT lineitem.*
FROM IDENTIFIER($source_lineitem_fqn) AS lineitem
INNER JOIN SELECTED_DEMO_ORDERS AS selected
  ON lineitem.L_ORDERKEY = selected.O_ORDERKEY;

CREATE OR REPLACE TABLE IDENTIFIER($demo_customer_fqn) AS
SELECT customers.*
FROM IDENTIFIER($source_customer_fqn) AS customers
WHERE customers.C_CUSTKEY IN (
  SELECT DISTINCT O_CUSTKEY
  FROM IDENTIFIER($demo_orders_fqn)
);

-- In a dbt Project object, execute either command with these vars:
--   snapshot --target dev --vars '{"use_mutable_tpch_source":true,"dev_schema_suffix":"MUTABLE_DEMO"}'
--   build --target dev --vars '{"use_mutable_tpch_source":true,"dev_schema_suffix":"MUTABLE_DEMO"}'

-- Mutation section: run after the first snapshot/build.
UPDATE IDENTIFIER($demo_customer_fqn) AS customers
SET
  C_ACCTBAL = C_ACCTBAL + 100,
  C_COMMENT = 'snapshot demo customer update ' || CURRENT_TIMESTAMP()
FROM (
  SELECT C_CUSTKEY
  FROM IDENTIFIER($demo_customer_fqn)
  ORDER BY C_CUSTKEY
  LIMIT 3
) AS selected
WHERE $apply_mutations
  AND customers.C_CUSTKEY = selected.C_CUSTKEY;

UPDATE IDENTIFIER($demo_orders_fqn) AS orders
SET
  O_ORDERSTATUS = 'F',
  O_COMMENT = 'snapshot demo order update ' || CURRENT_TIMESTAMP()
FROM (
  SELECT O_ORDERKEY
  FROM IDENTIFIER($demo_orders_fqn)
  ORDER BY O_ORDERKEY
  LIMIT 3
) AS selected
WHERE $apply_mutations
  AND orders.O_ORDERKEY = selected.O_ORDERKEY;

-- Verification after the second snapshot/build:
--   SELECT COUNT(*) FROM SNOWDBT_DEV.SNAPSHOT_MUTABLE_DEMO.SNAP_CUSTOMERS WHERE DBT_VALID_TO IS NOT NULL;
--   SELECT COUNT(*) FROM SNOWDBT_DEV.SNAPSHOT_MUTABLE_DEMO.SNAP_ORDERS WHERE DBT_VALID_TO IS NOT NULL;
