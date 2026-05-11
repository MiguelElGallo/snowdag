{% snapshot snap_customers %}

{{
    config(
        target_schema=snowdbt_schema_name('SNAPSHOT'),
        unique_key='customer_key',
        strategy='check',
        check_cols=[
            'customer_name',
            'customer_address',
            'nation_key',
            'phone_number',
            'account_balance',
            'market_segment',
            'customer_comment'
        ]
    )
}}

select *
from {{ ref('stg_customers') }}

{% endsnapshot %}
