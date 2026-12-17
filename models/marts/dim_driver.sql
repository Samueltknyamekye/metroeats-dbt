-- dim_driver: one row per driver version (Type 2).

SELECT
    FARM_FINGERPRINT(
        CONCAT(CAST(driver_id AS STRING), '|', CAST(version_number AS STRING))
    )                                                       AS driver_key,
    driver_id,
    driver_name,
    vehicle_type,
    region,
    status,
    hire_date,
    effective_date,
    expiration_date,
    is_current,
    version_number
FROM {{ ref('int_driver_versions') }}
