# MetroEats dbt project

ALY6600 Final Project, Milestone 3. Samuel Tweneboah-Kodua Nyamekye, Fall 2026.

This project transforms the five raw MetroEats tables in the BigQuery dataset
`final_project` into a star schema with two fact tables and six dimensions.

## Layers

| Layer | Models | Materialized as | Role |
| --- | --- | --- | --- |
| Staging | `stg_orders`, `stg_customers`, `stg_restaurants`, `stg_menu_items`, `stg_drivers` | views | One model per source table: clean, rename and cast. Only this layer uses `source()`. |
| Snapshots | `snap_customers`, `snap_drivers`, `snap_restaurants` | snapshot tables | SCD Type 2 history with the check strategy, because the sources have no `updated_at` column. |
| Intermediate | `int_order_lines`, `int_orders`, `int_restaurants_deduplicated`, `int_menu_items`, `int_customer_versions`, `int_driver_versions`, `int_restaurant_versions` | views | Reshaping: removing export copies, numbering lines, flagging Tukey quantity outliers, merging duplicate restaurants, rolling lines up to orders and effective-dating Type 2 versions. |
| Marts | `dim_customer`, `dim_driver`, `dim_restaurant`, `dim_menu_item`, `dim_date`, `dim_order_profile`, `fct_order_lines`, `fct_orders` | tables | The query-ready star schema: surrogate keys and point-in-time key lookups. |

## Grain

- `fct_order_lines`: one row per item line on a customer order.
- `fct_orders`: one row per customer order, holding the order-level tip.

## Tests

60 tests: 12 `unique`, 26 `not_null`, 5 `accepted_values`, 11 `relationships`
and 6 singular business-rule tests in `tests/`. Each test is annotated with the
downstream consequence of its failure in `models/staging/staging.yml`,
`models/marts/marts.yml` and `tests/singular_tests.yml`.

`dbt build` runs the snapshots, models and tests in dependency order.
