{% snapshot snap_customers %}

{{
    config(
        target_schema='metroeats_snapshots',
        unique_key='customer_id',
        strategy='check',
        check_cols=['city', 'state', 'zip', 'loyalty_tier']
    )
}}

-- Check strategy: fp_customers has no updated_at column, so dbt compares the
-- Type 2 columns with the current snapshot row and opens a new version when
-- any of them differs. Names (Type 1) and signup_date (Type 0) are left out
-- of check_cols, so editing them never opens a version.

SELECT
    customer_id,
    first_name,
    last_name,
    city,
    state,
    zip,
    loyalty_tier,
    signup_date
FROM {{ ref('stg_customers') }}

{% endsnapshot %}
