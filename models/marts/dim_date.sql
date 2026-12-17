-- dim_date: one row per calendar day, covering every year that holds an
-- order. date_key is the YYYYMMDD integer, the conventional date key.

WITH date_bounds AS (

    SELECT
        DATE_TRUNC(MIN(order_date), YEAR)                   AS first_date,
        DATE(EXTRACT(YEAR FROM MAX(order_date)), 12, 31)    AS last_date
    FROM {{ ref('int_orders') }}

),

calendar AS (

    SELECT full_date
    FROM date_bounds,
    UNNEST(GENERATE_DATE_ARRAY(first_date, last_date)) AS full_date

)

SELECT
    CAST(FORMAT_DATE('%Y%m%d', full_date) AS INT64)         AS date_key,
    full_date,
    FORMAT_DATE('%A', full_date)                            AS day_of_week_name,
    -- BigQuery numbers days 1 (Sunday) to 7 (Saturday).
    EXTRACT(DAYOFWEEK FROM full_date) IN (1, 7)             AS is_weekend,
    EXTRACT(MONTH FROM full_date)                           AS month_number,
    FORMAT_DATE('%B', full_date)                            AS month_name,
    EXTRACT(QUARTER FROM full_date)                         AS quarter_number,
    EXTRACT(YEAR FROM full_date)                            AS year_number,
    FORMAT_DATE('%Y-%m', full_date)                         AS year_month
FROM calendar
