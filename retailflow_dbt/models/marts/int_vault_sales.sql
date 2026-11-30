
{{ config(materialized='view') }}

WITH product_versions AS (
    SELECT
        product_hk,
        effective_from,
        product_description,
        hashdiff,
        COUNT(*) OVER (
            PARTITION BY product_hk, effective_from
        ) AS version_count,
        ROW_NUMBER() OVER (
            PARTITION BY product_hk, effective_from
            ORDER BY hashdiff
        ) AS version_rank
    FROM {{ ref('sat_product') }}
),

product_periods AS (
    SELECT
        product_hk,
        effective_from,
        LEAD(effective_from) OVER (
            PARTITION BY product_hk
            ORDER BY effective_from
        ) AS next_effective_from,
        CASE
            WHEN version_count = 1
            THEN product_description
            ELSE NULL
        END AS historical_product_description,
        version_count > 1 AS product_history_ambiguous
    FROM product_versions
    WHERE version_rank = 1
),

customer_versions AS (
    SELECT
        customer_hk,
        effective_from,
        country,
        hashdiff,
        COUNT(*) OVER (
            PARTITION BY customer_hk, effective_from
        ) AS version_count,
        ROW_NUMBER() OVER (
            PARTITION BY customer_hk, effective_from
            ORDER BY hashdiff
        ) AS version_rank
    FROM {{ ref('sat_customer') }}
),

customer_periods AS (
    SELECT
        customer_hk,
        effective_from,
        LEAD(effective_from) OVER (
            PARTITION BY customer_hk
            ORDER BY effective_from
        ) AS next_effective_from,
        CASE
            WHEN version_count = 1
            THEN country
            ELSE NULL
        END AS historical_customer_country,
        version_count > 1 AS customer_history_ambiguous
    FROM customer_versions
    WHERE version_rank = 1
),

invoice_versions AS (
    SELECT
        invoice_hk,
        invoice_date,
        source_year,
        hashdiff,
        COUNT(*) OVER (
            PARTITION BY invoice_hk, invoice_date
        ) AS version_count,
        ROW_NUMBER() OVER (
            PARTITION BY invoice_hk, invoice_date
            ORDER BY hashdiff
        ) AS version_rank
    FROM {{ ref('sat_invoice') }}
    WHERE invoice_date IS NOT NULL
),

invoice_periods AS (
    SELECT
        invoice_hk,
        invoice_date AS effective_from,
        LEAD(invoice_date) OVER (
            PARTITION BY invoice_hk
            ORDER BY invoice_date
        ) AS next_effective_from,
        CASE
            WHEN version_count = 1
            THEN source_year
            ELSE NULL
        END AS historical_invoice_source_year,
        version_count > 1 AS invoice_history_ambiguous
    FROM invoice_versions
    WHERE version_rank = 1
)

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
    l.invoice_product_hk,

    sp.historical_product_description,
    COALESCE(sp.product_history_ambiguous, FALSE)
        AS product_history_ambiguous,

    sc.historical_customer_country,
    COALESCE(sc.customer_history_ambiguous, FALSE)
        AS customer_history_ambiguous,

    si.historical_invoice_source_year,
    COALESCE(si.invoice_history_ambiguous, FALSE)
        AS invoice_history_ambiguous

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

LEFT JOIN product_periods AS sp
    ON v.product_hk = sp.product_hk
   AND v.invoice_date >= sp.effective_from
   AND (
       v.invoice_date < sp.next_effective_from
       OR sp.next_effective_from IS NULL
   )

LEFT JOIN customer_periods AS sc
    ON v.customer_hk = sc.customer_hk
   AND v.invoice_date >= sc.effective_from
   AND (
       v.invoice_date < sc.next_effective_from
       OR sc.next_effective_from IS NULL
   )

LEFT JOIN invoice_periods AS si
    ON v.invoice_hk = si.invoice_hk
   AND v.invoice_date >= si.effective_from
   AND (
       v.invoice_date < si.next_effective_from
       OR si.next_effective_from IS NULL
   )

CROSS JOIN LATERAL FLATTEN(
    INPUT => ARRAY_GENERATE_RANGE(0, v.occurrence_count)
) AS occurrence
