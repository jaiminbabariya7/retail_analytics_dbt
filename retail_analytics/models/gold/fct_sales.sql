{{
    config(
        materialized='incremental',
        incremental_strategy='merge',
        unique_key='sales_id',
        on_schema_change='append_new_columns',
        liquid_clustered_by=['date_sk', 'store_sk']
    )
}}

-- One row per sale. On incremental runs only new and recent dates are read,
-- and MERGE on sales_id updates late corrections without creating duplicates.
select
    sales_id,
    date_sk,
    store_sk,
    product_sk,
    customer_sk,
    promotion_sk,
    quantity,
    unit_price,
    {{ rnd_amt('gross_amount') }}    as gross_amount,
    {{ rnd_amt('discount_amount') }} as discount_amount,
    {{ rnd_amt('net_amount') }}      as net_amount,
    payment_method
from {{ ref('bronze_sales') }}

{% if is_incremental() %}
-- Reprocess the latest loaded date as well, to pick up late-arriving rows.
where date_sk >= (select coalesce(max(date_sk), 0) from {{ this }})
{% endif %}
