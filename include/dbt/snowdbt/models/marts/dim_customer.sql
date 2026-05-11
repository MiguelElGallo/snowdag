with current_customers as (

    select *
    from {{ ref('snap_customers') }}
    where dbt_valid_to is null

)

select
    customer_key,
    customer_name,
    customer_address,
    nation_key,
    phone_number,
    account_balance,
    market_segment,
    customer_comment,
    dbt_valid_from as customer_valid_from
from current_customers
