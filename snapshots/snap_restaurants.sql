{% snapshot snap_restaurants %}

{{
    config(
        target_schema='metroeats_snapshots',
        unique_key='restaurant_id',
        strategy='check',
        check_cols=['commission_rate', 'is_active']
    )
}}

-- Check strategy: fp_restaurants has no updated_at column. A new version
-- opens when the commission rate or the active flag changes, because past
-- commission must be calculated at the rate in force when each order was
-- placed. Name, cuisine and location are Type 1 and are left out.

SELECT
    restaurant_id,
    restaurant_name,
    cuisine,
    city,
    state,
    zip,
    commission_rate,
    is_active
FROM {{ ref('stg_restaurants') }}

{% endsnapshot %}
