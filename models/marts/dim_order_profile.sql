-- dim_order_profile: a junk dimension, one row per observed combination of
-- payment method and order status. Folding these two low-cardinality codes
-- into one small dimension keeps text flags out of the fact tables, and the
-- readable labels replace the raw codes in reports.

WITH combinations AS (

    SELECT DISTINCT
        payment_method,
        order_status
    FROM {{ ref('int_orders') }}

)

SELECT
    FARM_FINGERPRINT(CONCAT(payment_method, '|', order_status)) AS order_profile_key,
    payment_method,
    CASE payment_method
        WHEN 'apple_pay' THEN 'Apple Pay'
        WHEN 'paypal'    THEN 'PayPal'
        WHEN 'card'      THEN 'Card'
        ELSE INITCAP(REPLACE(payment_method, '_', ' '))
    END                                                     AS payment_method_name,
    CASE
        WHEN payment_method = 'card'                  THEN 'Card'
        WHEN payment_method IN ('apple_pay', 'paypal') THEN 'Digital wallet'
        ELSE 'Other'
    END                                                     AS payment_type,
    order_status,
    INITCAP(order_status)                                   AS order_status_name,
    order_status = 'delivered'                              AS is_delivered
FROM combinations
