{{ config(materialized='table') }}

-- Return rate and refund impact by store and product category.
with sales as (
    select
        f.store_sk,
        p.category,
        sum(f.quantity)   as units_sold,
        sum(f.net_amount) as net_revenue
    from {{ ref('fct_sales') }} f
    join {{ ref('dim_product') }} p on f.product_sk = p.product_sk
    group by f.store_sk, p.category
),

returns as (
    select
        r.store_sk,
        p.category,
        sum(r.returned_qty)  as units_returned,
        sum(r.refund_amount) as refund_amount
    from {{ ref('fct_returns') }} r
    join {{ ref('dim_product') }} p on r.product_sk = p.product_sk
    group by r.store_sk, p.category
)

select
    st.store_name,
    st.region,
    s.category,
    s.units_sold,
    coalesce(r.units_returned, 0)                                          as units_returned,
    round(coalesce(r.units_returned, 0) / nullif(s.units_sold, 0), 4)      as return_rate,
    {{ rnd_amt('s.net_revenue') }}                                         as net_revenue,
    {{ rnd_amt('coalesce(r.refund_amount, 0)') }}                          as refund_amount
from sales s
left join returns r
    on s.store_sk = r.store_sk and s.category = r.category
join {{ ref('dim_store') }} st
    on s.store_sk = st.store_sk
