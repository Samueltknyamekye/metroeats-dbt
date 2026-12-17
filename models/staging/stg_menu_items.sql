-- stg_menu_items: the menu item master, one row per menu item. All 214
-- items are kept, including item 51, which never appears on an order.

WITH source AS (

    SELECT * FROM {{ source('metroeats', 'fp_menu_items') }}

),

cleaned AS (

    SELECT
        CAST(item_id AS INT64)                      AS item_id,
        CAST(restaurant_id AS INT64)                AS restaurant_id,
        TRIM(item_name)                             AS item_name,
        INITCAP(TRIM(item_category))                AS item_category,
        CAST(base_price AS NUMERIC)                 AS base_price
    FROM source

)

SELECT * FROM cleaned
