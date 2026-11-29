{{ config(materialized='table') }}

SELECT
    SHA2(invoice_id, 256) AS invoice_hk,
    SHA2(product_id, 256) AS product_hk,
    SHA2(customer_id, 256) AS customer_hk,

    invoice_id,
    product_id,
    product_description,
    quantity,
    invoice_date,
    unit_price,
    customer_id,
    country,
    source_year,
    is_cancellation,
    line_amount,

    COUNT(*) AS occurrence_count

FROM {{ ref('stg_sales') }}

GROUP BY ALL