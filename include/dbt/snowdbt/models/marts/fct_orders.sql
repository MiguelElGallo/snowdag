{{
    config(
        materialized='incremental',
        unique_key='order_key',
        incremental_strategy='merge',
        cluster_by=['order_date_key'],
        on_schema_change='fail'
    )
}}

with current_orders as (

    select *
    from {{ ref('snap_orders') }}
    where dbt_valid_to is null
    {% if is_incremental() %}
        and (
            order_date >= (
                select dateadd(
                    day,
                    -7,
                    coalesce(max(to_date(order_date_key::varchar, 'YYYYMMDD')), '1900-01-01'::date)
                )
                from {{ this }}
            )
            or dbt_valid_from >= (
                select coalesce(max(order_valid_from), '1900-01-01'::timestamp_ntz)
                from {{ this }}
            )
        )
    {% endif %}

),

order_items as (

    select
        lineitem.order_key,
        count(*) as order_line_count,
        sum(quantity) as total_quantity,
        sum(extended_price) as gross_item_revenue,
        sum(extended_price * discount_rate) as discount_amount,
        sum(extended_price * (1 - discount_rate)) as net_item_revenue,
        sum(extended_price * (1 - discount_rate) * tax_rate) as tax_amount
    from {{ ref('stg_lineitem') }} as lineitem
    inner join current_orders as orders
        on lineitem.order_key = orders.order_key
    group by lineitem.order_key

)

select
    orders.order_key,
    orders.customer_key,
    to_number(to_char(orders.order_date, 'YYYYMMDD')) as order_date_key,
    orders.order_status,
    orders.order_priority,
    orders.clerk_name,
    orders.ship_priority,
    orders.total_price,
    coalesce(order_items.order_line_count, 0) as order_line_count,
    coalesce(order_items.total_quantity, 0) as total_quantity,
    coalesce(order_items.gross_item_revenue, 0) as gross_item_revenue,
    coalesce(order_items.discount_amount, 0) as discount_amount,
    coalesce(order_items.net_item_revenue, 0) as net_item_revenue,
    coalesce(order_items.tax_amount, 0) as tax_amount,
    coalesce(order_items.net_item_revenue + order_items.tax_amount, 0) as net_item_revenue_with_tax,
    orders.order_comment,
    orders.dbt_valid_from as order_valid_from
from current_orders as orders
left join order_items
    on orders.order_key = order_items.order_key
