-- Returns every order that holds two or more lines with the same item,
-- quantity and discount, the signature of an export copy. GROUP BY treats
-- two NULL discounts as equal, so copies with no recorded discount are
-- caught as well. The test passes when no rows are returned.

SELECT
    order_id,
    menu_item_key,
    quantity,
    discount_amount,
    COUNT(*)            AS line_rows
FROM {{ ref('fct_order_lines') }}
GROUP BY
    order_id,
    menu_item_key,
    quantity,
    discount_amount
HAVING COUNT(*) > 1
