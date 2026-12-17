-- dim_restaurant: one row per restaurant version (Type 2), surviving
-- records only, so the 42 source records become 40 restaurants.

SELECT
    FARM_FINGERPRINT(
        CONCAT(CAST(restaurant_id AS STRING), '|', CAST(version_number AS STRING))
    )                                                       AS restaurant_key,
    restaurant_id,
    restaurant_name,
    cuisine,
    city,
    state,
    zip,
    commission_rate,
    is_active,
    effective_date,
    expiration_date,
    is_current,
    version_number
FROM {{ ref('int_restaurant_versions') }}
