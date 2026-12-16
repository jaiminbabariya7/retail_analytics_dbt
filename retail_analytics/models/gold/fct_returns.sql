{{ config(materialized='table') }}

-- One row per returned product line, linked back to the original sale.
select
    r.sales_id,
    r.date_sk          as return_date_sk,
    r.store_sk,
    r.product_sk,
    s.customer_sk,
    r.returned_qty,
    r.return_reason,
    {{ rnd_amt('r.refund_amount') }} as refund_amount
from {{ ref('bronze_returns') }} r
left join {{ ref('bronze_sales') }} s
    on r.sales_id = s.sales_id
