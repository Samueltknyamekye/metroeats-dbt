-- dim_customer: one row per customer version (Type 2).
-- The surrogate key hashes the natural key with the version number, which
-- gives an INT64 that stays the same on every rebuild, so fact rows keep
-- pointing at the same version.

SELECT
    FARM_FINGERPRINT(
        CONCAT(CAST(customer_id AS STRING), '|', CAST(version_number AS STRING))
    )                                                       AS customer_key,
    customer_id,
    first_name,
    last_name,
    city,
    state,
    zip,
    loyalty_tier,
    signup_date,
    effective_date,
    expiration_date,
    is_current,
    version_number
FROM {{ ref('int_customer_versions') }}
