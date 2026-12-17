{% snapshot snap_drivers %}

{{
    config(
        target_schema='metroeats_snapshots',
        unique_key='driver_id',
        strategy='check',
        check_cols=['vehicle_type', 'region', 'status']
    )
}}

-- Check strategy: fp_drivers has no updated_at column. A new version opens
-- when vehicle_type, region or status changes. driver_name (Type 1) and
-- hire_date (Type 0) are left out of check_cols.

SELECT
    driver_id,
    driver_name,
    vehicle_type,
    region,
    hire_date,
    status
FROM {{ ref('stg_drivers') }}

{% endsnapshot %}
