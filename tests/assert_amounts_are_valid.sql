-- Returns rows that break MetroEats' basic amount rules: quantity and price
-- must be positive, and a recorded discount or tip cannot be negative.
-- NULL discounts and tips are allowed, because NULL means "not recorded".

SELECT
    'fct_order_lines'                   AS fact_table,
    CAST(order_line_key AS STRING)      AS record_key
FROM {{ ref('fct_order_lines') }}
WHERE quantity <= 0
   OR unit_price <= 0
   OR discount_amount < 0

UNION ALL

SELECT
    'fct_orders',
    CAST(order_id AS STRING)
FROM {{ ref('fct_orders') }}
WHERE tip_amount < 0
