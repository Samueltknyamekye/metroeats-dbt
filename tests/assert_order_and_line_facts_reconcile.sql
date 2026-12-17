-- Returns orders where the two fact tables disagree: an order present in only
-- one of them, or a line_count that differs from the order's rows in
-- fct_order_lines.

WITH lines_per_order AS (

    SELECT
        order_id,
        COUNT(*)                        AS line_rows
    FROM {{ ref('fct_order_lines') }}
    GROUP BY order_id

)

SELECT
    COALESCE(orders.order_id, lines.order_id) AS order_id,
    orders.line_count,
    lines.line_rows
FROM {{ ref('fct_orders') }} AS orders
FULL OUTER JOIN lines_per_order AS lines
    ON orders.order_id = lines.order_id
WHERE orders.order_id IS NULL
   OR lines.order_id IS NULL
   OR orders.line_count <> lines.line_rows
