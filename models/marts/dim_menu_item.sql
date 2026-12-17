-- dim_menu_item: one row per menu item (Type 1: current values only).
-- The price actually paid is kept on each fact row as unit_price, so this
-- dimension only needs the current catalogue price.

SELECT
    FARM_FINGERPRINT(CAST(item_id AS STRING))               AS menu_item_key,
    item_id,
    item_name,
    item_category,
    base_price,
    restaurant_id,
    restaurant_name,
    cuisine
FROM {{ ref('int_menu_items') }}
