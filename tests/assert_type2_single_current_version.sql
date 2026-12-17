-- Returns any customer, driver or restaurant that does not have exactly one
-- current version (is_current = 'Y') in its Type 2 dimension.

SELECT
    'dim_customer'                      AS dimension,
    customer_id                         AS natural_key,
    COUNTIF(is_current = 'Y')           AS current_versions
FROM {{ ref('dim_customer') }}
GROUP BY customer_id
HAVING COUNTIF(is_current = 'Y') <> 1

UNION ALL

SELECT
    'dim_driver',
    driver_id,
    COUNTIF(is_current = 'Y')
FROM {{ ref('dim_driver') }}
GROUP BY driver_id
HAVING COUNTIF(is_current = 'Y') <> 1

UNION ALL

SELECT
    'dim_restaurant',
    restaurant_id,
    COUNTIF(is_current = 'Y')
FROM {{ ref('dim_restaurant') }}
GROUP BY restaurant_id
HAVING COUNTIF(is_current = 'Y') <> 1
