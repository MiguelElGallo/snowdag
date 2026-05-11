with order_dates as (

    select distinct order_date
    from {{ ref('stg_orders') }}

)

select
    to_number(to_char(order_date, 'YYYYMMDD')) as order_date_key,
    order_date,
    year(order_date) as order_year,
    quarter(order_date) as order_quarter,
    month(order_date) as order_month,
    monthname(order_date) as order_month_name,
    day(order_date) as order_day_of_month,
    dayofweekiso(order_date) as order_day_of_week,
    dayname(order_date) as order_day_name,
    weekiso(order_date) as order_week_of_year
from order_dates
