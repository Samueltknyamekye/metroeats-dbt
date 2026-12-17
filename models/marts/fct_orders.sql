-- fct_orders: one row per customer order, the companion to fct_order_lines.
-- It holds tip_amount, which MetroEats records once per order: stored on the
-- line fact it would repeat on every line and be summed once per line.
-- Keys are looked up exactly as in fct_order_lines, so both facts share the
-- same conformed dimensions.

WITH orders AS (

    SELECT * FROM {{ ref('int_orders') }}

),

dates AS (

    SELECT * FROM {{ ref('dim_date') }}

),

customers AS (

    SELECT * FROM {{ ref('dim_customer') }}

),

restaurants AS (

    SELECT * FROM {{ ref('dim_restaurant') }}

),

drivers AS (

    SELECT * FROM {{ ref('dim_driver') }}

),

order_profiles AS (

    SELECT * FROM {{ ref('dim_order_profile') }}

)

SELECT
    orders.order_id,
    orders.order_datetime,
    dates.date_key,
    customers.customer_key,
    restaurants.restaurant_key,
    drivers.driver_key,
    order_profiles.order_profile_key,
    orders.tip_amount,
    orders.line_count
FROM orders
LEFT JOIN dates
    ON  orders.order_date = dates.full_date
LEFT JOIN customers
    ON  orders.customer_id = customers.customer_id
    AND orders.order_date BETWEEN customers.effective_date AND customers.expiration_date
LEFT JOIN restaurants
    ON  orders.restaurant_id = restaurants.restaurant_id
    AND orders.order_date BETWEEN restaurants.effective_date AND restaurants.expiration_date
LEFT JOIN drivers
    ON  orders.driver_id = drivers.driver_id
    AND orders.order_date BETWEEN drivers.effective_date AND drivers.expiration_date
LEFT JOIN order_profiles
    ON  orders.payment_method = order_profiles.payment_method
    AND orders.order_status = order_profiles.order_status
