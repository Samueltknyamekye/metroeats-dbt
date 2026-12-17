-- int_customer_versions: one row per version of each customer, with Type 2
-- effective dating.
--   Type 2: city, state, zip, loyalty_tier come from the snapshot version.
--   Type 1: first_name, last_name come from the current record, so a
--           correction overwrites every version.
--   Type 0: signup_date keeps the value captured in the first snapshot.

WITH snapshot_rows AS (

    SELECT * FROM {{ ref('snap_customers') }}

),

current_customers AS (

    SELECT * FROM {{ ref('stg_customers') }}

),

versioned AS (

    SELECT
        customer_id,
        city,
        state,
        zip,
        loyalty_tier,
        -- FIRST_VALUE over the versions in time order returns the earliest
        -- captured signup_date, so a later edit to the source cannot move it.
        FIRST_VALUE(signup_date) OVER (
            PARTITION BY customer_id
            ORDER BY dbt_valid_from
        )                                                   AS signup_date,
        dbt_valid_from,
        dbt_valid_to,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY dbt_valid_from
        )                                                   AS version_number
    FROM snapshot_rows

)

SELECT
    versioned.customer_id,
    current_customers.first_name,
    current_customers.last_name,
    versioned.city,
    versioned.state,
    versioned.zip,
    versioned.loyalty_tier,
    versioned.signup_date,
    -- The first snapshot was taken after every order in the export, so
    -- version 1 must also cover that earlier history: it starts on
    -- 1900-01-01. Later versions start on the day dbt detected the change.
    CASE
        WHEN versioned.version_number = 1 THEN DATE '1900-01-01'
        ELSE DATE(versioned.dbt_valid_from)
    END                                                     AS effective_date,
    -- A version ends the day before its successor starts; the current
    -- version is open-ended.
    COALESCE(
        DATE_SUB(DATE(versioned.dbt_valid_to), INTERVAL 1 DAY),
        DATE '9999-12-31'
    )                                                       AS expiration_date,
    IF(versioned.dbt_valid_to IS NULL, 'Y', 'N')            AS is_current,
    versioned.version_number
FROM versioned
LEFT JOIN current_customers
    ON versioned.customer_id = current_customers.customer_id
