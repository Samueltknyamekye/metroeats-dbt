-- fct_order_lines: one row per item line on a customer order.
-- Every dimension key is looked up here. Customer, restaurant and driver keys
-- are matched to the version in effect on the order date, so a later Type 2
-- change never rewrites history. LEFT JOINs keep every line: a failed lookup
-- surfaces as a NULL key that the not_null tests catch, instead of an INNER
-- JOIN silently dropping revenue.

WITH order_lines AS (

    SELECT * FROM {{ ref('int_order_lines') }}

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

menu_items AS (

    SELECT * FROM {{ ref('dim_menu_item') }}

),

drivers AS (

    SELECT * FROM {{ ref('dim_driver') }}

),

order_profiles AS (

    SELECT * FROM {{ ref('dim_order_profile') }}

)

SELECT
    FARM_FINGERPRINT(
        CONCAT(CAST(lines.order_id AS STRING), '|', CAST(lines.line_number AS STRING))
    )                                                       AS order_line_key,
    lines.order_id,
    lines.line_number,
    dates.date_key,
    customers.customer_key,
    restaurants.restaurant_key,
    menu_items.menu_item_key,
    drivers.driver_key,
    order_profiles.order_profile_key,
    lines.quantity,
    lines.unit_price,
    lines.line_total,
    lines.discount_amount,
    lines.is_quantity_outlier
FROM order_lines AS lines
LEFT JOIN dates
    ON  lines.order_date = dates.full_date
LEFT JOIN customers
    ON  lines.customer_id = customers.customer_id
    AND lines.order_date BETWEEN customers.effective_date AND customers.expiration_date
LEFT JOIN restaurants
    ON  lines.restaurant_id = restaurants.restaurant_id
    AND lines.order_date BETWEEN restaurants.effective_date AND restaurants.expiration_date
LEFT JOIN menu_items
    ON  lines.item_id = menu_items.item_id
LEFT JOIN drivers
    ON  lines.driver_id = drivers.driver_id
    AND lines.order_date BETWEEN drivers.effective_date AND drivers.expiration_date
LEFT JOIN order_profiles
    ON  lines.payment_method = order_profiles.payment_method
    AND lines.order_status = order_profiles.order_status
