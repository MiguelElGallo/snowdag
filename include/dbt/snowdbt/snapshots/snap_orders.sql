{% snapshot snap_orders %}

{{
    config(
        target_schema=snowdbt_schema_name('SNAPSHOT'),
        unique_key='order_key',
        strategy='check',
        check_cols=[
            'customer_key',
            'order_status',
            'total_price',
            'order_date',
            'order_priority',
            'clerk_name',
            'ship_priority',
            'order_comment'
        ]
    )
}}

select *
from {{ ref('stg_orders') }}

{% endsnapshot %}
