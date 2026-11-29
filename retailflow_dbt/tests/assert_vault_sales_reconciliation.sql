
WITH staging_totals AS (
    SELECT
        COUNT(*) AS transaction_lines,
        ROUND(SUM(line_amount), 2) AS net_sales,
        ROUND(SUM(
            CASE
                WHEN NOT is_cancellation
                     AND quantity > 0
                     AND unit_price >= 0
                THEN line_amount
                ELSE 0
            END
        ), 2) AS gross_sales
    FROM {{ ref('stg_sales') }}
),

vault_totals AS (
    SELECT
        COUNT(*) AS transaction_lines,
        ROUND(SUM(line_amount), 2) AS net_sales,
        ROUND(SUM(
            CASE
                WHEN NOT is_cancellation
                     AND quantity > 0
                     AND unit_price >= 0
                THEN line_amount
                ELSE 0
            END
        ), 2) AS gross_sales
    FROM {{ ref('int_vault_sales') }}
)

SELECT
    s.transaction_lines AS staging_lines,
    v.transaction_lines AS vault_lines,
    s.net_sales AS staging_net_sales,
    v.net_sales AS vault_net_sales,
    s.gross_sales AS staging_gross_sales,
    v.gross_sales AS vault_gross_sales
FROM staging_totals s
CROSS JOIN vault_totals v
WHERE s.transaction_lines <> v.transaction_lines
   OR s.net_sales <> v.net_sales
   OR s.gross_sales <> v.gross_sales
