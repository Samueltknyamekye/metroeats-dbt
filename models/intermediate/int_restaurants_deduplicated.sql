-- int_restaurants_deduplicated: one row per source restaurant record (42),
-- mapped to the record that survives the merge.
-- Restaurants 41 and 42 repeat restaurants 1 and 2: the same name once case
-- is ignored, in the same city (Milestone 2, Query 8). Each record maps to
-- the lowest restaurant_id sharing its name and city, which is the record
-- that carries the orders. Descriptive attributes come from the survivor.

WITH restaurants AS (

    SELECT * FROM {{ ref('stg_restaurants') }}

),

id_map AS (

    SELECT
        restaurant_id,
        MIN(restaurant_id) OVER (
            PARTITION BY LOWER(restaurant_name), LOWER(city)
        )                                                   AS surviving_restaurant_id
    FROM restaurants

)

SELECT
    id_map.restaurant_id,
    id_map.surviving_restaurant_id,
    id_map.restaurant_id <> id_map.surviving_restaurant_id  AS is_duplicate_record,
    survivor.restaurant_name,
    survivor.cuisine,
    survivor.city,
    survivor.state,
    survivor.zip
FROM id_map
INNER JOIN restaurants AS survivor
    ON id_map.surviving_restaurant_id = survivor.restaurant_id
