-- Returns order lines whose line_total differs from unit_price x quantity by
-- more than half a cent. Any row returned fails the test.

SELECT
    order_line_key,
    order_id,
    line_number,
    quantity,
    unit_price,
    line_total
FROM {{ ref('fct_order_lines') }}
WHERE ABS(line_total - unit_price * quantity) > 0.005
