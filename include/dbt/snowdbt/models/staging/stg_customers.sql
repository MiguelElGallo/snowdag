with customer_source as (

    select *
    from {{ snowdbt_tpch_source('customer') }}

),

customers_in_window as (

    select distinct o_custkey::number as customer_key
    from {{ snowdbt_tpch_source('orders') }}
    where o_orderdate::date >= {{ snowdbt_tpch_order_date_floor() }}

)

select
    customers.c_custkey::number as customer_key,
    customers.c_name::varchar as customer_name,
    customers.c_address::varchar as customer_address,
    customers.c_nationkey::number as nation_key,
    customers.c_phone::varchar as phone_number,
    customers.c_acctbal::number(18, 2) as account_balance,
    customers.c_mktsegment::varchar as market_segment,
    customers.c_comment::varchar as customer_comment
from customer_source as customers
inner join customers_in_window
    on customers.c_custkey::number = customers_in_window.customer_key
