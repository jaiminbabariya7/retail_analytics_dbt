{{ config(materialized='table') }}

select
    date_sk,
    date,
    day,
    month,
    month_name,
    quarter,
    year,
    day_of_week,
    day_name,
    is_weekend
from {{ ref('bronze_date') }}
