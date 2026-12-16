SELECT
    *
FROM
    {{ ref('bronze_sales')}}
WHERE
    gross_amount < 0 OR net_amount < 0

/*
Singular Test: Fails if gross_amount or net_amount is negative in bronze_sales
*/