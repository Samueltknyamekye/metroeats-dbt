-- int_menu_items: one row per menu item, with the owning restaurant's current
-- name and cuisine flattened in. Carrying them here, rather than a key to
-- dim_restaurant, keeps dim_menu_item a single-level dimension, so the star
-- is not snowflaked.

WITH items AS (

    SELECT * FROM {{ ref('stg_menu_items') }}

),

restaurants AS (

    SELECT * FROM {{ ref('int_restaurants_deduplicated') }}

)

SELECT
    items.item_id,
    items.item_name,
    items.item_category,
    items.base_price,
    restaurants.surviving_restaurant_id                     AS restaurant_id,
    restaurants.restaurant_name,
    restaurants.cuisine
FROM items
LEFT JOIN restaurants
    ON items.restaurant_id = restaurants.restaurant_id
