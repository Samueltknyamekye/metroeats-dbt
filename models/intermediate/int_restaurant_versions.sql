-- int_restaurant_versions: one row per version of each surviving restaurant,
-- with Type 2 effective dating.
--   Type 2: commission_rate, is_active come from the snapshot version.
--   Type 1: name, cuisine and location come from the surviving record.
-- The two merged duplicate records (41 and 42) are excluded.

WITH snapshot_rows AS (

    SELECT * FROM {{ ref('snap_restaurants') }}

),

survivors AS (

    SELECT *
    FROM {{ ref('int_restaurants_deduplicated') }}
    WHERE NOT is_duplicate_record

),

versioned AS (

    SELECT
        restaurant_id,
        commission_rate,
        is_active,
        dbt_valid_from,
        dbt_valid_to,
        ROW_NUMBER() OVER (
            PARTITION BY restaurant_id
            ORDER BY dbt_valid_from
        )                                                   AS version_number
    FROM snapshot_rows

)

SELECT
    versioned.restaurant_id,
    survivors.restaurant_name,
    survivors.cuisine,
    survivors.city,
    survivors.state,
    survivors.zip,
    versioned.commission_rate,
    versioned.is_active,
    -- Version 1 covers all history before the first snapshot.
    CASE
        WHEN versioned.version_number = 1 THEN DATE '1900-01-01'
        ELSE DATE(versioned.dbt_valid_from)
    END                                                     AS effective_date,
    COALESCE(
        DATE_SUB(DATE(versioned.dbt_valid_to), INTERVAL 1 DAY),
        DATE '9999-12-31'
    )                                                       AS expiration_date,
    IF(versioned.dbt_valid_to IS NULL, 'Y', 'N')            AS is_current,
    versioned.version_number
FROM versioned
INNER JOIN survivors
    ON versioned.restaurant_id = survivors.restaurant_id
