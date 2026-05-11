{{
    config(
        materialized='incremental',
        unique_key=['order_key', 'line_number'],
        incremental_strategy='merge',
        cluster_by=['order_date_key'],
        on_schema_change='fail'
    )
}}

with orders as (

    select *
    from {{ ref('stg_orders') }}
    {% if is_incremental() %}
        where order_date >= (
            select dateadd(
                day,
                -7,
                coalesce(max(to_date(order_date_key::varchar, 'YYYYMMDD')), '1900-01-01'::date)
            )
            from {{ this }}
        )
    {% endif %}

)

select
    lineitem.order_key,
    lineitem.line_number,
    lineitem.part_key,
    lineitem.supplier_key,
    orders.customer_key,
    to_number(to_char(orders.order_date, 'YYYYMMDD')) as order_date_key,
    lineitem.ship_date,
    lineitem.commit_date,
    lineitem.receipt_date,
    lineitem.quantity,
    lineitem.extended_price,
    lineitem.discount_rate,
    lineitem.tax_rate,
    lineitem.extended_price * lineitem.discount_rate as discount_amount,
    lineitem.extended_price * (1 - lineitem.discount_rate) as net_item_revenue,
    lineitem.extended_price * (1 - lineitem.discount_rate) * lineitem.tax_rate as tax_amount,
    lineitem.extended_price * (1 - lineitem.discount_rate) * (1 + lineitem.tax_rate) as net_item_revenue_with_tax,
    lineitem.return_flag,
    lineitem.line_status,
    lineitem.ship_instructions,
    lineitem.ship_mode,
    lineitem.line_comment
from {{ ref('stg_lineitem') }} as lineitem
inner join orders
    on lineitem.order_key = orders.order_key
