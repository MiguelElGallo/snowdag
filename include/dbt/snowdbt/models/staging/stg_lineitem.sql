with lineitem_source as (

    select *
    from {{ snowdbt_tpch_source('lineitem') }}

),

orders_in_window as (

    select o_orderkey::number as order_key
    from {{ snowdbt_tpch_source('orders') }}
    where o_orderdate::date >= {{ snowdbt_tpch_order_date_floor() }}

)

select
    lineitem.l_orderkey::number as order_key,
    lineitem.l_partkey::number as part_key,
    lineitem.l_suppkey::number as supplier_key,
    lineitem.l_linenumber::number as line_number,
    lineitem.l_quantity::number(18, 2) as quantity,
    lineitem.l_extendedprice::number(18, 2) as extended_price,
    lineitem.l_discount::number(18, 4) as discount_rate,
    lineitem.l_tax::number(18, 4) as tax_rate,
    lineitem.l_returnflag::varchar as return_flag,
    lineitem.l_linestatus::varchar as line_status,
    lineitem.l_shipdate::date as ship_date,
    lineitem.l_commitdate::date as commit_date,
    lineitem.l_receiptdate::date as receipt_date,
    lineitem.l_shipinstruct::varchar as ship_instructions,
    lineitem.l_shipmode::varchar as ship_mode,
    lineitem.l_comment::varchar as line_comment
from lineitem_source as lineitem
inner join orders_in_window as orders
    on lineitem.l_orderkey::number = orders.order_key
where lineitem.l_shipdate::date >= {{ snowdbt_tpch_order_date_floor() }}
