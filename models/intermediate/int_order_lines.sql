-- int_order_lines: one row per genuine order line, with a stable line
-- number, the surviving restaurant ID and a Tukey outlier flag on quantity.

WITH staged_lines AS (

    SELECT * FROM {{ ref('stg_orders') }}

),

restaurant_map AS (

    SELECT
        restaurant_id,
        surviving_restaurant_id
    FROM {{ ref('int_restaurants_deduplicated') }}

),

-- Three of the 23 repeated (order_id, item_id) pairs are export copies: two
-- match in every column, and the third differs only in the capitalization of
-- item_category, a column staging does not carry forward. DISTINCT keeps one
-- row of each. The 20 pairs that differ in quantity or discount are separate
-- purchases, so they survive.
distinct_lines AS (

    SELECT DISTINCT * FROM staged_lines

),

-- After DISTINCT, no two lines in an order share item, quantity and discount,
-- so this ordering never ties and line_number is the same on every run.
numbered_lines AS (

    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY item_id, quantity, discount_amount
        )                                                   AS line_number
    FROM distinct_lines

),

-- Tukey's rule flags a quantity above Q3 + 1.5 x IQR. PERCENTILE_CONT is a
-- window function: OVER () spans every line, so each row carries the same
-- Q1 and Q3, and DISTINCT reduces them to one row. On the current export
-- Q1 = 1 and Q3 = 2, so the fence is 3.5.
quantity_quartiles AS (

    SELECT DISTINCT
        PERCENTILE_CONT(quantity, 0.25) OVER ()             AS q1_quantity,
        PERCENTILE_CONT(quantity, 0.75) OVER ()             AS q3_quantity
    FROM distinct_lines

),

quantity_fence AS (

    SELECT
        q3_quantity + 1.5 * (q3_quantity - q1_quantity)     AS upper_fence
    FROM quantity_quartiles

)

SELECT
    lines.order_id,
    lines.line_number,
    lines.order_datetime,
    lines.order_date,
    lines.customer_id,
    -- Orders are attributed to the surviving restaurant record, so a merged
    -- duplicate can never hold revenue of its own.
    restaurant_map.surviving_restaurant_id                  AS restaurant_id,
    lines.driver_id,
    lines.item_id,
    lines.payment_method,
    lines.order_status,
    lines.quantity,
    lines.unit_price,
    lines.line_total,
    lines.discount_amount,
    lines.tip_amount,
    lines.quantity > fence.upper_fence                      AS is_quantity_outlier
FROM numbered_lines AS lines
LEFT JOIN restaurant_map
    ON lines.restaurant_id = restaurant_map.restaurant_id
CROSS JOIN quantity_fence AS fence
