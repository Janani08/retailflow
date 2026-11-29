
{{ config(materialized='view') }}

SELECT
    v.invoice_id,
    v.product_id,
    v.product_description,
    v.quantity,
    v.invoice_date,
    v.unit_price,
    v.customer_id,
    v.country,
    v.source_year,
    v.is_cancellation,
    v.line_amount,

    i.invoice_hk,
    p.product_hk,
    c.customer_hk,
    l.invoice_product_hk

FROM {{ ref('vault_sales_lines') }} AS v

LEFT JOIN {{ ref('hub_invoice') }} AS i
    ON v.invoice_hk = i.invoice_hk

LEFT JOIN {{ ref('hub_product') }} AS p
    ON v.product_hk = p.product_hk

LEFT JOIN {{ ref('hub_customer') }} AS c
    ON v.customer_hk = c.customer_hk

LEFT JOIN {{ ref('link_invoice_product') }} AS l
    ON v.invoice_hk = l.invoice_hk
   AND v.product_hk = l.product_hk

CROSS JOIN LATERAL FLATTEN(
    INPUT => ARRAY_GENERATE_RANGE(0, v.occurrence_count)
) AS occurrence
