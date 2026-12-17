-- int_driver_versions: one row per version of each driver, with Type 2
-- effective dating.
--   Type 2: vehicle_type, region, status come from the snapshot version.
--   Type 1: driver_name comes from the current record.
--   Type 0: hire_date keeps the value captured in the first snapshot.

WITH snapshot_rows AS (

    SELECT * FROM {{ ref('snap_drivers') }}

),

current_drivers AS (

    SELECT * FROM {{ ref('stg_drivers') }}

),

versioned AS (

    SELECT
        driver_id,
        vehicle_type,
        region,
        status,
        FIRST_VALUE(hire_date) OVER (
            PARTITION BY driver_id
            ORDER BY dbt_valid_from
        )                                                   AS hire_date,
        dbt_valid_from,
        dbt_valid_to,
        ROW_NUMBER() OVER (
            PARTITION BY driver_id
            ORDER BY dbt_valid_from
        )                                                   AS version_number
    FROM snapshot_rows

)

SELECT
    versioned.driver_id,
    current_drivers.driver_name,
    versioned.vehicle_type,
    versioned.region,
    versioned.status,
    versioned.hire_date,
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
LEFT JOIN current_drivers
    ON versioned.driver_id = current_drivers.driver_id
