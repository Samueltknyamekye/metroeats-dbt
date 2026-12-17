-- Returns any restaurant record marked as a duplicate that has order lines in
-- the source. The merge rule is only safe while merged records hold no
-- orders of their own.

SELECT
    staged.restaurant_id,
    COUNT(*)                            AS order_lines
FROM {{ ref('stg_orders') }} AS staged
INNER JOIN {{ ref('int_restaurants_deduplicated') }} AS restaurants
    ON staged.restaurant_id = restaurants.restaurant_id
WHERE restaurants.is_duplicate_record
GROUP BY staged.restaurant_id
