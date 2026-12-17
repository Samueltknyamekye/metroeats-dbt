-- stg_orders: the order export, one row per raw item line.
-- Staging cleans, renames and casts only. The customer, restaurant and item
-- descriptions copied onto every line are not carried forward, because the
-- master tables are their system of record.

WITH source AS (

    SELECT * FROM {{ source('metroeats', 'fp_orders') }}

),

cleaned AS (

    SELECT
        CAST(order_id AS INT64)                     AS order_id,
        CAST(order_datetime AS DATETIME)            AS order_datetime,
        DATE(CAST(order_datetime AS DATETIME))      AS order_date,
        CAST(customer_id AS INT64)                  AS customer_id,
        CAST(restaurant_id AS INT64)                AS restaurant_id,
        CAST(driver_id AS INT64)                    AS driver_id,
        CAST(item_id AS INT64)                      AS item_id,
        -- Each column has five raw spellings: payment method collapses to
        -- three codes (paypal, apple_pay, card) and order status to two
        -- (delivered, cancelled).
        LOWER(TRIM(payment_method))                 AS payment_method,
        LOWER(TRIM(order_status))                   AS order_status,
        CAST(quantity AS INT64)                     AS quantity,
        CAST(unit_price AS NUMERIC)                 AS unit_price,
        CAST(line_total AS NUMERIC)                 AS line_total,
        -- A NULL discount or tip means "not recorded", not zero: both columns
        -- also hold recorded zeros, so NULL stays NULL.
        CAST(discount AS NUMERIC)                   AS discount_amount,
        CAST(tip AS NUMERIC)                        AS tip_amount
    FROM source

)

SELECT * FROM cleaned
