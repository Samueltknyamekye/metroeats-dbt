-- MetroEats Final Project, Milestone 3: Analytical Queries
-- ALY6600, Fall 2026
-- Samuel Tweneboah-Kodua Nyamekye
--
-- All three queries read the star schema that dbt builds in the BigQuery
-- dataset metroeats_dbt. Revenue counts delivered lines only and excludes
-- lines above the Tukey quantity fence (is_quantity_outlier), the same rule
-- used since Milestone 2.

-- Q1. Within each cuisine, which three restaurants earn the most delivered
--     revenue, and what share of the cuisine's revenue does each one hold?
WITH restaurant_revenue AS (
    SELECT
        rest.cuisine,
        rest.restaurant_id,
        rest.restaurant_name,
        SUM(fct.line_total)                                 AS delivered_revenue
    FROM metroeats_dbt.fct_order_lines AS fct
    INNER JOIN metroeats_dbt.dim_restaurant AS rest
        ON fct.restaurant_key = rest.restaurant_key
    INNER JOIN metroeats_dbt.dim_order_profile AS prof
        ON fct.order_profile_key = prof.order_profile_key
    WHERE prof.is_delivered
      AND NOT fct.is_quantity_outlier
    -- Grouping by the natural key, not restaurant_key, keeps all Type 2
    -- versions of one restaurant together.
    GROUP BY rest.cuisine, rest.restaurant_id, rest.restaurant_name
),
ranked AS (
    SELECT
        cuisine,
        restaurant_name,
        ROUND(delivered_revenue, 2)                         AS delivered_revenue,
        -- PARTITION BY cuisine restarts the ranking for every cuisine.
        -- DENSE_RANK gives tied restaurants the same rank without skipping
        -- the next one, so a tie cannot push a restaurant out of the top 3.
        DENSE_RANK() OVER (
            PARTITION BY cuisine
            ORDER BY delivered_revenue DESC
        )                                                   AS revenue_rank,
        -- The same partition with no ORDER BY sums the whole cuisine, which
        -- is the denominator of each restaurant's share.
        ROUND(100 * delivered_revenue / SUM(delivered_revenue) OVER (
            PARTITION BY cuisine
        ), 1)                                               AS share_of_cuisine_pct
    FROM restaurant_revenue
)
SELECT
    cuisine,
    revenue_rank,
    restaurant_name,
    delivered_revenue,
    share_of_cuisine_pct
FROM ranked
WHERE revenue_rank <= 3
ORDER BY cuisine, revenue_rank;

-- Q2. How did delivered revenue build up month by month in each year, and
--     what does a three-month moving average show once single-month swings
--     are smoothed out?
WITH monthly AS (
    SELECT
        dt.year_number,
        dt.month_number,
        dt.year_month,
        COUNT(DISTINCT fct.order_id)                        AS delivered_orders,
        SUM(fct.line_total)                                 AS delivered_revenue
    FROM metroeats_dbt.fct_order_lines AS fct
    INNER JOIN metroeats_dbt.dim_date AS dt
        ON fct.date_key = dt.date_key
    INNER JOIN metroeats_dbt.dim_order_profile AS prof
        ON fct.order_profile_key = prof.order_profile_key
    WHERE prof.is_delivered
      AND NOT fct.is_quantity_outlier
    GROUP BY dt.year_number, dt.month_number, dt.year_month
),
data_end AS (
    SELECT MAX(dt.full_date)                                AS last_order_date
    FROM metroeats_dbt.fct_order_lines AS fct
    INNER JOIN metroeats_dbt.dim_date AS dt
        ON fct.date_key = dt.date_key
),
complete_months AS (
    -- A month counts only if the export covers its last day. The export ends
    -- on 4 February 2025, so February 2025 is dropped: Milestone 2 Query 9
    -- showed it with 16 delivered orders, which would read as a collapse.
    SELECT monthly.*
    FROM monthly
    CROSS JOIN data_end
    WHERE LAST_DAY(DATE(monthly.year_number, monthly.month_number, 1))
          <= data_end.last_order_date
)
SELECT
    year_month,
    delivered_orders,
    ROUND(delivered_revenue, 2)                             AS delivered_revenue,
    -- Running total: PARTITION BY year restarts the total each January, and
    -- ORDER BY month accumulates every month up to the current one.
    ROUND(SUM(delivered_revenue) OVER (
        PARTITION BY year_number
        ORDER BY month_number
    ), 2)                                                   AS year_to_date_revenue,
    -- Moving average: no partition, so the window runs across the year end.
    -- ROWS BETWEEN 2 PRECEDING AND CURRENT ROW averages exactly three
    -- physical months; the first two months average the months available.
    ROUND(AVG(delivered_revenue) OVER (
        ORDER BY year_number, month_number
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 2)                                                   AS moving_avg_3_month
FROM complete_months
ORDER BY year_number, month_number;

-- Q3. How many days pass between a customer's consecutive delivered orders,
--     and do higher loyalty tiers reorder sooner?
WITH delivered_orders AS (
    SELECT
        cust.customer_id,
        cust.loyalty_tier,                  -- tier of the version in effect on the order date
        ord.order_id,
        ord.order_datetime
    FROM metroeats_dbt.fct_orders AS ord
    INNER JOIN metroeats_dbt.dim_customer AS cust
        ON ord.customer_key = cust.customer_key
    INNER JOIN metroeats_dbt.dim_order_profile AS prof
        ON ord.order_profile_key = prof.order_profile_key
    WHERE prof.is_delivered
),
order_gaps AS (
    SELECT
        customer_id,
        loyalty_tier,
        -- LAG returns the same customer's previous delivered order. The
        -- partition is the natural key customer_id, not customer_key, so a
        -- Type 2 change (for example a tier upgrade) does not split one
        -- customer's history into two sequences. order_id breaks ties
        -- between orders placed at the same moment.
        DATETIME_DIFF(
            order_datetime,
            LAG(order_datetime) OVER (
                PARTITION BY customer_id
                ORDER BY order_datetime, order_id
            ),
            DAY
        )                                                   AS days_since_previous_order
    FROM delivered_orders
)
SELECT
    loyalty_tier,
    COUNT(DISTINCT customer_id)                             AS customers,
    -- A customer's first order has no predecessor (NULL gap), so COUNT of the
    -- gap counts repeat orders only.
    COUNT(days_since_previous_order)                        AS repeat_orders,
    ROUND(AVG(days_since_previous_order), 1)                AS avg_days_between_orders,
    -- APPROX_QUANTILES splits the gaps into two halves; OFFSET(1) is the
    -- boundary between them, the median.
    APPROX_QUANTILES(days_since_previous_order, 2)[OFFSET(1)] AS median_days_between_orders
FROM order_gaps
GROUP BY loyalty_tier
ORDER BY avg_days_between_orders;
