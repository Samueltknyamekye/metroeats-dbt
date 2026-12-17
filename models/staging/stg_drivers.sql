-- stg_drivers: the driver master, one row per driver.

WITH source AS (

    SELECT * FROM {{ source('metroeats', 'fp_drivers') }}

),

cleaned AS (

    SELECT
        CAST(driver_id AS INT64)                    AS driver_id,
        TRIM(driver_name)                           AS driver_name,
        INITCAP(TRIM(vehicle_type))                 AS vehicle_type,
        INITCAP(TRIM(region))                       AS region,
        CAST(hire_date AS DATE)                     AS hire_date,
        INITCAP(TRIM(status))                       AS status
    FROM source

)

SELECT * FROM cleaned
