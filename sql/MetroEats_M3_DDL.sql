-- MetroEats Final Project, Milestone 3: Star Schema DDL
-- ALY6600, Fall 2026
-- Samuel Tweneboah-Kodua Nyamekye
--
-- Eight tables: six dimensions and two facts. Surrogate keys are INT64
-- values that the dbt models generate with FARM_FINGERPRINT; date_key is the
-- YYYYMMDD integer. BigQuery records PRIMARY KEY and FOREIGN KEY constraints
-- but does not enforce them, so they are declared NOT ENFORCED and the dbt
-- unique, not_null and relationships tests enforce them instead.
-- The 9999-12-31 expiration date and the 'Y' current flag are set when rows
-- are loaded, because BigQuery DDL does not take column defaults here.

CREATE SCHEMA IF NOT EXISTS metroeats_star;

-- dim_date: one row per calendar day (Type 0: calendar facts never change).
CREATE TABLE metroeats_star.dim_date (
    date_key            INT64   NOT NULL,   -- Surrogate key, YYYYMMDD
    full_date           DATE    NOT NULL,   -- Natural key
    day_of_week_name    STRING  NOT NULL,
    is_weekend          BOOL    NOT NULL,
    month_number        INT64   NOT NULL,
    month_name          STRING  NOT NULL,
    quarter_number      INT64   NOT NULL,
    year_number         INT64   NOT NULL,
    year_month          STRING  NOT NULL,   -- e.g. 2024-08
    PRIMARY KEY (date_key) NOT ENFORCED
);

-- dim_customer: one row per customer version (Type 2 on city, state, zip
-- and loyalty_tier; Type 1 on names; Type 0 on signup_date).
CREATE TABLE metroeats_star.dim_customer (
    customer_key        INT64   NOT NULL,   -- Surrogate key, one per version
    customer_id         INT64   NOT NULL,   -- Natural key from fp_customers
    first_name          STRING,
    last_name           STRING,
    city                STRING  NOT NULL,
    state               STRING  NOT NULL,
    zip                 STRING  NOT NULL,   -- Text, to keep leading zeros
    loyalty_tier        STRING  NOT NULL,
    signup_date         DATE    NOT NULL,
    effective_date      DATE    NOT NULL,   -- SCD: first day of this version
    expiration_date     DATE    NOT NULL,   -- SCD: last day; 9999-12-31 if current
    is_current          STRING  NOT NULL,   -- SCD: 'Y' or 'N'
    version_number      INT64   NOT NULL,   -- SCD: 1 for the first version
    PRIMARY KEY (customer_key) NOT ENFORCED
);

-- dim_driver: one row per driver version (Type 2 on vehicle_type, region
-- and status; Type 1 on driver_name; Type 0 on hire_date).
CREATE TABLE metroeats_star.dim_driver (
    driver_key          INT64   NOT NULL,   -- Surrogate key, one per version
    driver_id           INT64   NOT NULL,   -- Natural key from fp_drivers
    driver_name         STRING,
    vehicle_type        STRING  NOT NULL,
    region              STRING  NOT NULL,
    status              STRING  NOT NULL,
    hire_date           DATE    NOT NULL,
    effective_date      DATE    NOT NULL,
    expiration_date     DATE    NOT NULL,
    is_current          STRING  NOT NULL,
    version_number      INT64   NOT NULL,
    PRIMARY KEY (driver_key) NOT ENFORCED
);

-- dim_restaurant: one row per version of each surviving restaurant (Type 2
-- on commission_rate and is_active; Type 1 on name, cuisine and location).
CREATE TABLE metroeats_star.dim_restaurant (
    restaurant_key      INT64   NOT NULL,   -- Surrogate key, one per version
    restaurant_id       INT64   NOT NULL,   -- Natural key of the surviving record
    restaurant_name     STRING  NOT NULL,
    cuisine             STRING  NOT NULL,
    city                STRING  NOT NULL,
    state               STRING  NOT NULL,
    zip                 STRING  NOT NULL,
    commission_rate     NUMERIC NOT NULL,   -- Fraction of gross revenue, 0.12 to 0.20
    is_active           BOOL    NOT NULL,
    effective_date      DATE    NOT NULL,
    expiration_date     DATE    NOT NULL,
    is_current          STRING  NOT NULL,
    version_number      INT64   NOT NULL,
    PRIMARY KEY (restaurant_key) NOT ENFORCED
);

-- dim_menu_item: one row per menu item (Type 1), with the owning
-- restaurant's name and cuisine flattened in so the star is not snowflaked.
CREATE TABLE metroeats_star.dim_menu_item (
    menu_item_key       INT64   NOT NULL,   -- Surrogate key
    item_id             INT64   NOT NULL,   -- Natural key from fp_menu_items
    item_name           STRING  NOT NULL,
    item_category       STRING  NOT NULL,
    base_price          NUMERIC NOT NULL,   -- Current catalogue price
    restaurant_id       INT64   NOT NULL,   -- Owning restaurant (Type 1)
    restaurant_name     STRING  NOT NULL,   -- Flattened from the restaurant
    cuisine             STRING  NOT NULL,   -- Flattened from the restaurant
    PRIMARY KEY (menu_item_key) NOT ENFORCED
);

-- dim_order_profile: junk dimension, one row per observed combination of
-- payment method and order status (codes and is_delivered Type 0; labels Type 1).
CREATE TABLE metroeats_star.dim_order_profile (
    order_profile_key   INT64   NOT NULL,   -- Surrogate key
    payment_method      STRING  NOT NULL,   -- Code: card, paypal, apple_pay
    payment_method_name STRING  NOT NULL,   -- Label: Card, PayPal, Apple Pay
    payment_type        STRING  NOT NULL,   -- Card or Digital wallet
    order_status        STRING  NOT NULL,   -- Code: delivered, cancelled
    order_status_name   STRING  NOT NULL,   -- Label: Delivered, Cancelled
    is_delivered        BOOL    NOT NULL,
    PRIMARY KEY (order_profile_key) NOT ENFORCED
);

-- fct_order_lines: one row per item line on a customer order.
CREATE TABLE metroeats_star.fct_order_lines (
    order_line_key      INT64   NOT NULL,   -- Surrogate key of the line
    order_id            INT64   NOT NULL,   -- Degenerate dimension
    line_number         INT64   NOT NULL,   -- Degenerate dimension
    date_key            INT64   NOT NULL,
    customer_key        INT64   NOT NULL,
    restaurant_key      INT64   NOT NULL,
    menu_item_key       INT64   NOT NULL,
    driver_key          INT64   NOT NULL,
    order_profile_key   INT64   NOT NULL,
    quantity            INT64   NOT NULL,   -- Fully additive
    unit_price          NUMERIC NOT NULL,   -- Non-additive: price actually paid
    line_total          NUMERIC NOT NULL,   -- Fully additive: unit_price x quantity
    discount_amount     NUMERIC,            -- Fully additive; NULL = not recorded
    is_quantity_outlier BOOL    NOT NULL,   -- Quantity above the Tukey fence
    PRIMARY KEY (order_line_key) NOT ENFORCED,
    FOREIGN KEY (date_key)          REFERENCES metroeats_star.dim_date (date_key)                   NOT ENFORCED,
    FOREIGN KEY (customer_key)      REFERENCES metroeats_star.dim_customer (customer_key)           NOT ENFORCED,
    FOREIGN KEY (restaurant_key)    REFERENCES metroeats_star.dim_restaurant (restaurant_key)       NOT ENFORCED,
    FOREIGN KEY (menu_item_key)     REFERENCES metroeats_star.dim_menu_item (menu_item_key)         NOT ENFORCED,
    FOREIGN KEY (driver_key)        REFERENCES metroeats_star.dim_driver (driver_key)               NOT ENFORCED,
    FOREIGN KEY (order_profile_key) REFERENCES metroeats_star.dim_order_profile (order_profile_key) NOT ENFORCED
);

-- fct_orders: one row per customer order, holding the order-level tip.
CREATE TABLE metroeats_star.fct_orders (
    order_id            INT64    NOT NULL,  -- Primary key and degenerate dimension
    order_datetime      DATETIME NOT NULL,  -- Time of day, for ordering same-day orders
    date_key            INT64    NOT NULL,
    customer_key        INT64    NOT NULL,
    restaurant_key      INT64    NOT NULL,
    driver_key          INT64    NOT NULL,
    order_profile_key   INT64    NOT NULL,
    tip_amount          NUMERIC,            -- Fully additive at order grain; NULL = not recorded
    line_count          INT64    NOT NULL,  -- Fully additive
    PRIMARY KEY (order_id) NOT ENFORCED,
    FOREIGN KEY (date_key)          REFERENCES metroeats_star.dim_date (date_key)                   NOT ENFORCED,
    FOREIGN KEY (customer_key)      REFERENCES metroeats_star.dim_customer (customer_key)           NOT ENFORCED,
    FOREIGN KEY (restaurant_key)    REFERENCES metroeats_star.dim_restaurant (restaurant_key)       NOT ENFORCED,
    FOREIGN KEY (driver_key)        REFERENCES metroeats_star.dim_driver (driver_key)               NOT ENFORCED,
    FOREIGN KEY (order_profile_key) REFERENCES metroeats_star.dim_order_profile (order_profile_key) NOT ENFORCED
);
