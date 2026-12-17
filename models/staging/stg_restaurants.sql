-- stg_restaurants: the restaurant master, one row per restaurant record.
-- All 42 records are kept here. The two duplicate records are resolved in
-- int_restaurants_deduplicated, because merging is reshaping, not cleaning.

WITH source AS (

    SELECT * FROM {{ source('metroeats', 'fp_restaurants') }}

),

cleaned AS (

    SELECT
        CAST(restaurant_id AS INT64)                AS restaurant_id,
        TRIM(restaurant_name)                       AS restaurant_name,
        -- 'sushi' and 'Sushi' are one cuisine. BBQ is an acronym, so it stays
        -- upper case; INITCAP alone would return 'Bbq'.
        CASE
            WHEN UPPER(TRIM(cuisine)) = 'BBQ' THEN 'BBQ'
            ELSE INITCAP(TRIM(cuisine))
        END                                         AS cuisine,
        TRIM(city)                                  AS city,
        UPPER(TRIM(state))                          AS state,
        LPAD(TRIM(CAST(zip AS STRING)), 5, '0')     AS zip,
        CAST(commission_rate AS NUMERIC)            AS commission_rate,
        -- The source flag is 0 or 1; a BOOL states its meaning directly.
        CAST(is_active AS INT64) = 1                AS is_active
    FROM source

)

SELECT * FROM cleaned
