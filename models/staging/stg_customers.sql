-- stg_customers: the customer master, one row per customer.
-- email and phone are not carried forward: no model uses them, and contact
-- details are personal data that the warehouse does not need.

WITH source AS (

    SELECT * FROM {{ source('metroeats', 'fp_customers') }}

),

cleaned AS (

    SELECT
        CAST(customer_id AS INT64)                  AS customer_id,
        TRIM(first_name)                            AS first_name,
        TRIM(last_name)                             AS last_name,
        TRIM(city)                                  AS city,
        UPPER(TRIM(state))                          AS state,
        -- ZIP codes are text. LPAD restores a leading zero if a load ever
        -- types the column as a number (Boston ZIP codes begin with 0).
        LPAD(TRIM(CAST(zip AS STRING)), 5, '0')     AS zip,
        INITCAP(TRIM(loyalty_tier))                 AS loyalty_tier,
        CAST(signup_date AS DATE)                   AS signup_date
    FROM source

)

SELECT * FROM cleaned
