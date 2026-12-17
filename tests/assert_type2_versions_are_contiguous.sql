-- Returns any Type 2 version whose successor does not start exactly one day
-- after it expires. A later start leaves a gap of dates with no version; an
-- earlier start makes two versions overlap.

WITH versions AS (

    SELECT 'dim_customer' AS dimension, customer_id AS natural_key,
           version_number, effective_date, expiration_date
    FROM {{ ref('dim_customer') }}

    UNION ALL

    SELECT 'dim_driver', driver_id,
           version_number, effective_date, expiration_date
    FROM {{ ref('dim_driver') }}

    UNION ALL

    SELECT 'dim_restaurant', restaurant_id,
           version_number, effective_date, expiration_date
    FROM {{ ref('dim_restaurant') }}

),

with_successor AS (

    SELECT
        *,
        -- LEAD looks one version ahead within the same natural key.
        LEAD(effective_date) OVER (
            PARTITION BY dimension, natural_key
            ORDER BY version_number
        )                               AS next_effective_date
    FROM versions

)

SELECT *
FROM with_successor
WHERE next_effective_date IS NOT NULL
  AND next_effective_date <> DATE_ADD(expiration_date, INTERVAL 1 DAY)
