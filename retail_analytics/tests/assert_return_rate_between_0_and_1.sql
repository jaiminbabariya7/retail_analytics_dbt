-- Singular test: a return rate outside 0-1 means returns are mismatched to sales.
select *
from {{ ref('mart_return_rate_by_store_category') }}
where return_rate < 0 or return_rate > 1
