-- int_orders: one row per order, built from the order lines.
-- Order-level values (time, customer, restaurant, driver, payment method,
-- status and tip) repeat on every line of an order, so grouping by them
-- returns exactly one row per order_id. tip_amount lives here, at the grain
-- where it was recorded, so it is counted once per order.

SELECT
    order_id,
    order_datetime,
    order_date,
    customer_id,
    restaurant_id,
    driver_id,
    payment_method,
    order_status,
    tip_amount,
    COUNT(*)                                                AS line_count
FROM {{ ref('int_order_lines') }}
GROUP BY
    order_id,
    order_datetime,
    order_date,
    customer_id,
    restaurant_id,
    driver_id,
    payment_method,
    order_status,
    tip_amount
