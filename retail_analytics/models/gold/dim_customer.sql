{{ config(materialized='table') }}

-- Current version of each customer, taken from the SCD Type 2 snapshot.
select
    customer_sk,
    customer_code,
    first_name,
    last_name,
    gender,
    email,
    phone,
    loyalty_tier,
    signup_date,
    dbt_valid_from as valid_from
from {{ ref('customer_snapshot') }}
where dbt_valid_to is null
