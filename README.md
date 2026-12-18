# MetroEats Analytics Engineering Project

ALY6600 Final Project, Fall 2026. Samuel Tweneboah-Kodua Nyamekye, Master of Professional Studies in Analytics, Northeastern University, Vancouver.

This repository turns five raw MetroEats tables in Google BigQuery into a tested Kimball star schema with dbt, and the star schema feeds a Tableau dashboard. The pipeline builds 20 models and 3 snapshots and runs 61 tests, 84 nodes in all, and the latest `dbt build` passed all 84 with no warnings and no errors.

## Contents

1. Project overview
2. Repository structure
3. Data sources
4. Dimensional model
5. SCD decisions
6. dbt pipeline and DAG
7. Testing strategy
8. Dashboard
9. Assumptions and limitations
10. Setup instructions
11. Milestone trail
12. AI use and references

## 1. Project overview

MetroEats is a food-delivery platform that connects 200 customers, 40 restaurants and 30 drivers. Its raw order export cannot be trusted as delivered. Sixty-two lines record a quantity of 99 and carry 47.1% of reported gross revenue, and the tip is repeated on every line of an order, which overstates tips by 92.6% when the lines are summed. The project therefore answers one business question: which revenue figures can MetroEats trust, and what do they say about its partners and its loyal customers?

The work ran in four milestones: profiling and normalization (Milestone 1), analytical SQL and a schema comparison (Milestone 2), the star schema and this dbt pipeline (Milestone 3), and the dashboard and presentation (Milestone 4). The dashboard answers three questions from the star schema:

| Business question | Finding |
| --- | --- |
| Is delivered revenue growing once monthly swings are smoothed? | 2024 delivered revenue was $79,780.78, and the second half earned 4.2% more than the first. Single months swing by $2,321.24, while the three-month moving average stays within an $827.74 band. |
| Which partners carry each cuisine? | In BBQ, Sushi and Salads, one restaurant earns more than half of the cuisine's delivered revenue. Smoke Stack #3 alone holds 61.7% of BBQ. |
| Does the loyalty tier change how customers behave? | No. Gold customers wait 32.8 days between delivered orders on average, against 31.0 for Silver and 30.1 for Bronze, so the highest tier reorders the slowest. |

## 2. Repository structure

```
metroeats-dbt/
├── dbt_project.yml        project name, folder paths and materializations
├── models/
│   ├── staging/           5 views, one per raw table; staging.yml declares the sources and tests
│   ├── intermediate/      7 views that reshape the data; intermediate.yml documents them
│   └── marts/             6 dimensions and 2 facts, built as tables; marts.yml holds their tests
├── snapshots/             3 check-strategy snapshots that record SCD Type 2 history
├── tests/                 7 singular business-rule tests; singular_tests.yml explains each one
├── sql/
│   ├── MetroEats_M3_DDL.sql                  CREATE TABLE statements for the star schema
│   └── MetroEats_M3_Analytical_Queries.sql   three window-function queries on the star schema
└── docs/
    ├── erd.png            entity relationship diagram of the star schema
    ├── dag.png            dbt lineage graph from dbt Cloud
    └── dashboard.png      the Tableau dashboard
```

## 3. Data sources

The five raw tables sit in the BigQuery dataset `final_project` (location US), loaded from the MetroEats CSV files provided with the course. Only the staging models read them, through `source('metroeats', ...)`.

| Table | Rows | Content |
| --- | --- | --- |
| `fp_orders` | 5,011 | Order export, one row per item line, covering 2,600 orders from 1 January 2024 to 4 February 2025 |
| `fp_customers` | 200 | Customer master |
| `fp_restaurants` | 42 | Restaurant master; restaurants 41 and 42 duplicate restaurants 1 and 2 |
| `fp_menu_items` | 214 | Menu item master; item 51 never appears on an order |
| `fp_drivers` | 30 | Driver master |

Profiling found the issues below. Each one is handled in a named place in the pipeline, so none of them is fixed by hand.

| Issue found in profiling | Size | Where the pipeline handles it |
| --- | --- | --- |
| Inconsistent spelling of codes | Five raw spellings of three payment methods and five of two order statuses; mixed case in item category and cuisine (for example, 'sushi' and 'Sushi') | Standardized in staging (`stg_orders`, `stg_menu_items`, `stg_restaurants`) |
| Implausible quantities | 62 lines at quantity 99 carry $88,811.91 of $188,399.92 gross revenue (47.1%) | Flagged by a Tukey upper fence of 3.5 as `is_quantity_outlier`, never deleted |
| Tip repeated on every line of an order | $11,233.00 summed per line against $5,831.50 counted once per order | Stored once per order in `fct_orders` |
| Missing discounts and tips | 782 discounts (15.61%) and 898 tips (17.92%) are NULL | Kept as NULL, meaning "not recorded", never replaced with zero |
| Export copies | 3 of the 23 repeated (order_id, item_id) pairs are copies; the other 20 are separate purchases | Copies removed in `int_order_lines` (5,011 lines become 5,008) |
| Duplicate restaurants | Restaurants 41 and 42 repeat 1 and 2 by name and city | Merged in `int_restaurants_deduplicated` (42 records become 40 restaurants) |
| Location error on one order line | Customer 5 recorded in Round Rock on order 100089 | Customer attributes come from the customer master, never from the export |

## 4. Dimensional model

The model follows Kimball's four steps.

**Business process.** Order fulfilment, from a customer placing an order to its delivery or cancellation. The order export supplies the events, and the four master tables supply the dimensions.

**Grain.** Two fact tables share the same dimensions:

- `fct_order_lines`: one row per menu item line on a customer order (5,008 rows). This is the atomic grain. An order grain would lose revenue by menu category and the line-level outlier flag, and a unit grain would add about 13,500 rows, 6,138 of them from the 62 implausible lines, without answering any new question.
- `fct_orders`: one row per customer order (2,600 rows). The tip belongs to the delivery, not to a line, so it is stored here once per order. Allocating it across lines would be arbitrary.

![Star schema ERD](docs/erd.png)

**Dimensions.**

| Dimension | Grain | Rows | Notes |
| --- | --- | --- | --- |
| `dim_customer` | One row per customer version | 200 customers (201 rows after the Type 2 demonstration) | Type 2 on location and loyalty tier |
| `dim_driver` | One row per driver version | 30 drivers | Type 2 on vehicle, region and status |
| `dim_restaurant` | One row per restaurant version | 40 restaurants | Type 2 on commission rate and active flag |
| `dim_menu_item` | One row per menu item | 214 items, including item 51, which never sold | Restaurant name and cuisine are flattened in, so the star never snowflakes |
| `dim_date` | One row per calendar day | 731 days (2024 and 2025) | Integer key in YYYYMMDD form |
| `dim_order_profile` | One row per observed payment method and status combination | 6 | Junk dimension: one key replaces two low-cardinality codes on every fact row |

**Measures.**

| Measure | Fact | Additivity |
| --- | --- | --- |
| `quantity` | `fct_order_lines` | Fully additive |
| `line_total` | `fct_order_lines` | Fully additive; gross revenue, equal to unit price times quantity on every line |
| `discount_amount` | `fct_order_lines` | Fully additive; NULL means not recorded |
| `unit_price` | `fct_order_lines` | Non-additive; averaged, never summed |
| `is_quantity_outlier` | `fct_order_lines` | Flag; filters revenue rather than measuring it |
| `tip_amount` | `fct_orders` | Fully additive, because it is stored once per order |
| `line_count` | `fct_orders` | Fully additive |

`order_id` and `line_number` are degenerate dimensions on the line fact, and `order_id` is the degenerate dimension on the order fact. `fct_orders` also keeps `order_datetime`, a timestamp rather than a degenerate dimension, so that orders placed on the same day can be put in sequence. There is no semi-additive measure, because the model stores no balances or snapshots of levels.

**Keys.** Type 2 dimensions hash the natural key with the version number, `FARM_FINGERPRINT(natural key | version_number)`, so each version keeps a stable key across rebuilds. `dim_menu_item` hashes `item_id`, `dim_order_profile` hashes its two codes, and `dim_date` uses YYYYMMDD. Each fact row looks up the dimension version whose effective dates contain the order date. The full DDL is in `sql/MetroEats_M3_DDL.sql`.

## 5. SCD decisions

Each attribute's type answers one question: would overwriting it change a figure that MetroEats has already reported?

| Dimension | Type 2 (new version) | Type 1 (overwrite) | Type 0 (fixed) | Reasoning |
| --- | --- | --- | --- | --- |
| `dim_customer` | city, state, zip, loyalty_tier | first_name, last_name | signup_date | Revenue is reported by tier and by location, so overwriting either would move past orders into a different segment. A corrected name changes no figure. |
| `dim_driver` | vehicle_type, region, status | driver_name | hire_date | Past deliveries must stay credited to the region and vehicle in force at the time, and a driver who becomes inactive must keep the deliveries already made. |
| `dim_restaurant` | commission_rate, is_active | restaurant_name, cuisine, city, state, zip | none | Overwriting a renegotiated commission rate would restate commission already earned. Name, cuisine and location edits are treated as corrections, a documented trade-off. |
| `dim_menu_item` | none | all attributes | none | The price actually paid is stored in the fact as `unit_price`, so a menu edit restates nothing. |
| `dim_date` | none | none | all attributes | Calendar facts never change. |
| `dim_order_profile` | none | none | all attributes | A code combination never changes; a new one becomes a new row. |

**Implementation.**

- The raw tables have no `updated_at` column, so the three snapshots use dbt's check strategy. Each run compares the Type 2 columns listed in `check_cols` with the current snapshot row and opens a new version when any of them differs.
- The snapshots read the staging models, not the raw tables, so a change in raw capitalisation never opens a false version.
- The `int_*_versions` models number the versions, then set the effective and expiration dates. The first version is effective from 1900-01-01, and a later version starts on the day dbt detected the change. Each version expires on the day before the next one starts, and the current version expires on 9999-12-31 with `is_current = 'Y'`.
- Type 1 attributes are read from the current staging row and applied to every version. Type 0 attributes are taken from the first version.

**Demonstration.** Customer 12, Cole Kim of Boston, was Bronze while spending $891.23 across 28 delivered orders. I changed his tier to Silver in `fp_customers` and ran the snapshot again: the first snapshot ran at 03:38:21 UTC and the second at 04:12:12 UTC on 17 December 2026. `dim_customer` now holds the two versions below, and all 59 of his order lines still join to version 1.

| Version | Loyalty tier | Effective date | Expiration date | is_current |
| --- | --- | --- | --- | --- |
| 1 | Bronze | 1900-01-01 | 2026-12-16 | N |
| 2 | Silver | 2026-12-17 | 9999-12-31 | Y |

A Type 1 overwrite would have moved his 28 orders into Silver and widened the Silver–Bronze gap in average spend per customer from $20.35 to about $33.71.

## 6. dbt pipeline and DAG

| Layer | Models | Materialized as | Role |
| --- | --- | --- | --- |
| Staging | `stg_orders`, `stg_customers`, `stg_restaurants`, `stg_menu_items`, `stg_drivers` | Views | One model per raw table: clean, rename and cast. Only this layer uses `source()`. |
| Snapshots | `snap_customers`, `snap_drivers`, `snap_restaurants` | Snapshot tables in `metroeats_snapshots` | SCD Type 2 history with the check strategy |
| Intermediate | `int_order_lines`, `int_orders`, `int_restaurants_deduplicated`, `int_menu_items`, `int_customer_versions`, `int_driver_versions`, `int_restaurant_versions` | Views | Reshaping: removing export copies, numbering lines, flagging quantity outliers, merging duplicate restaurants, rolling lines up to orders and effective-dating Type 2 versions |
| Marts | `dim_customer`, `dim_driver`, `dim_restaurant`, `dim_menu_item`, `dim_date`, `dim_order_profile`, `fct_order_lines`, `fct_orders` | Tables | The query-ready star schema: surrogate keys and point-in-time key lookups |

Staging and intermediate models are views because they are cheap to rebuild and always reflect the current source. Marts are tables, so the dashboard and the analytical queries read the star schema without recomputing its joins.

![dbt lineage graph](docs/dag.png)

The lineage graph reads from left to right: the five sources feed the five staging views, three staging views feed the snapshots, the intermediate views combine staging and snapshot output, and the marts end in the two facts. `dbt build` runs snapshots, models and tests in this dependency order, so a failing test stops every model downstream of it.

| Run | Result |
| --- | --- |
| First `dbt build` | Success in 46.0 seconds, 83 of 83 nodes passed |
| `dbt snapshot` after the Type 2 change | Success in 14.2 seconds, 3 snapshots passed |
| Second `dbt build` | Success in 44.4 seconds, 83 of 83 nodes passed |
| `dbt build` after the Milestone 3 feedback fixes | Success, 84 of 84 nodes passed (the 61st test is new) |

## 7. Testing strategy

The 61 tests sit where the pipeline is fragile, and each test's description in the YAML files names the figure that would be wrong if it failed.

| Test type | Count | What it protects |
| --- | --- | --- |
| `unique` | 12 | Natural keys in staging and surrogate keys in the marts. A repeated `customer_id` would duplicate every version of that customer, and a repeated `order_line_key` means a dimension join fanned out and counted a line's revenue twice. |
| `not_null` | 26 | Keys and required measures. The facts use left joins for key lookups, so a failed lookup becomes a NULL key that a test catches, instead of a row that silently disappears with its revenue. |
| `accepted_values` | 5 | Standardized codes: order status, payment method, loyalty tier, restaurant status and `is_current`. A new spelling would drop orders out of delivered revenue. |
| `relationships` | 11 | Every fact key points to an existing dimension row. |
| Singular | 7 | Business rules listed below |

| Singular test | Rule | Consequence of failure |
| --- | --- | --- |
| `assert_line_total_equals_unit_price_times_quantity` | Line total equals unit price times quantity | Gross revenue, and the commission calculated from it, would silently become net revenue |
| `assert_amounts_are_valid` | Quantity and unit price are positive; a recorded discount or tip is not negative | A refund recorded as a sale would lower a restaurant's revenue and commission |
| `assert_type2_single_current_version` | Each customer, driver and restaurant has exactly one current version | Current-customer counts, such as the 64 Bronze customers, would double count or drop people |
| `assert_type2_versions_are_contiguous` | Versions neither overlap nor leave gaps | Overlaps would match one order to two versions and double its revenue; gaps would lose it |
| `assert_order_and_line_facts_reconcile` | Both facts describe the same 2,600 orders and lines | Tips would be paired with the wrong number of lines |
| `assert_merged_restaurants_have_no_orders` | Merged restaurant records hold no orders | Orders would be credited to a different restaurant |
| `assert_no_export_copies` | No two lines in one order share item, quantity and discount | Two of the three export copies would add $33.09 to delivered revenue |

All 60 Milestone 3 tests passed both before and after the Type 2 change; the two Type 2 tests matter most at that moment, because a change is when versions can overlap.

**Correction after the Milestone 3 feedback.** The unique test on `order_line_key` was first described as the guard against the three export copies, but it cannot catch them. `line_number` numbers the rows of each order, so if the `DISTINCT` in `int_order_lines` were removed, each copy would receive its own `line_number` and its own key, and the unique test would still pass. Its annotation now names the failure it does catch: a dimension join that fans out and repeats a line. The copies are guarded by the new singular test `assert_no_export_copies`. A local run with the `DISTINCT` removed confirmed both points: only the new test failed.

## 8. Dashboard

The dashboard is a Tableau Desktop workbook connected live to the BigQuery dataset `metroeats_dbt`. It queries only the star schema. The line-level views relate `fct_order_lines` to `dim_date`, `dim_restaurant`, `dim_customer` and `dim_order_profile` on their surrogate keys. The loyalty view runs Query 3 from `sql/MetroEats_M3_Analytical_Queries.sql` as Custom SQL over `fct_orders`, `dim_customer` and `dim_order_profile`.

![MetroEats dashboard](docs/dashboard.png)

| Element | Business question | Star schema tables |
| --- | --- | --- |
| KPI row: delivered revenue, delivered orders, average order value, cancellation rate | How large is the delivered business, and how much of it is lost to cancellations? | `fct_order_lines`, `dim_order_profile` |
| Monthly revenue with a three-month moving average | Is delivered revenue growing once monthly swings are smoothed? | `fct_order_lines`, `dim_date`, `dim_order_profile` |
| Revenue share by restaurant within cuisine | Which partners carry each cuisine's revenue? | `fct_order_lines`, `dim_restaurant`, `dim_order_profile` |
| Days between delivered orders by loyalty tier | Do higher loyalty tiers reorder sooner? | `fct_orders`, `dim_customer`, `dim_order_profile` |
| Filters: cuisine and customer state | Lets a stakeholder narrow the KPI, trend and partner views to one cuisine or one market | `dim_restaurant`, `dim_customer` |

Delivered revenue sums `line_total` on delivered orders and leaves out the 62 lines flagged as quantity outliers. The trend view stops at January 2025, because the export ends on 4 February 2025.

The views build one story: revenue is stable and rising slowly, it rests on a few partners in each cuisine, and the loyalty programme does not change behaviour. The action that follows is to protect the three partners that each hold more than half of a cuisine's revenue and to rebuild the tier rules on spending and reorder frequency.

## 9. Assumptions and limitations

1. **Type 2 history starts at the first snapshot.** Every first version is effective from 1900-01-01, so the model assumes that no Type 2 attribute changed before the first snapshot on 17 December 2026. Consequence: every 2024 order joins to the values captured on that date. If a customer moved from Bronze to Silver during 2024, all of that customer's 2024 orders are reported under Silver.
2. **The check strategy dates the detection, not the change.** Without an `updated_at` column, a new version starts on the day dbt notices the change. Consequence: orders placed between a change and the next snapshot join to the old version. The project has no scheduled job yet; a daily job in dbt Cloud would limit that error to one day.
3. **The three export copies are an assumption.** Two copies are identical and one differs only in capitalisation, and the source system has not confirmed that they are copies. Consequence: if they were real purchases, delivered revenue is understated by $33.09 ($14.70 in January 2024 and $18.39 in December 2024).
4. **The outlier rule is fixed to this export.** The fence of 3.5 comes from this export's quartiles (Q1 = 1, Q3 = 2), and the 62 flagged lines stay in the fact. Consequence: any query that ignores `is_quantity_outlier` includes $88,811.91 of implausible revenue. A future export with genuine catering orders would need the fence recomputed.
5. **Missing discounts and tips make totals lower bounds.** 782 discounts and 898 tips were not recorded. Consequence: total discounts and tips are understated by an unknown amount, and tip averages describe only the orders that recorded one.
6. **The restaurant merge rule depends on name and city.** Restaurants 41 and 42 hold no orders, so merging them moves no revenue. Consequence: two genuinely different restaurants with the same name in the same city would be merged. The singular test catches this only once the second restaurant takes orders.
7. **Surrogate keys depend on snapshot history.** Type 2 keys hash the natural key with the version number. Consequence: if the snapshot tables were dropped, version numbers would restart, the history would be lost and fact rows would be re-keyed. The snapshot tables must be backed up, never rebuilt.
8. **There is one development environment.** All models build into `metroeats_dbt` and the snapshots into `metroeats_snapshots`; there is no production environment, scheduled job or pull-request check. Consequence: a faulty change reaches the dataset that the dashboard reads as soon as it is built, and the 61 tests are the only guard.
9. **The data are a static, partial export.** The export ends on 4 February 2025, so February 2025 is incomplete and is left out of the monthly views. The junk dimension holds only the six observed combinations of payment method and status. Consequence: the figures describe one export and do not refresh, and a new payment method would fail the `accepted_values` test until the model is updated.

## 10. Setup instructions

### Prerequisites

- A Google Cloud project with BigQuery enabled.
- The five MetroEats CSV files: `fp_orders`, `fp_customers`, `fp_restaurants`, `fp_menu_items` and `fp_drivers`.
- Either a dbt Cloud account, or Python 3.9 or later for dbt Core 1.10 or later (the YAML uses the `arguments:` syntax introduced in dbt 1.10).
- Tableau Desktop, for the dashboard only.

### Step 1. Clone the repository

```bash
git clone https://github.com/Samueltknyamekye/metroeats-dbt.git
cd metroeats-dbt
```

### Step 2. Load the raw tables into BigQuery

1. In the BigQuery console, create a dataset named `final_project` in location US. The sources declare no database, so dbt reads `final_project` from the same Google Cloud project that it writes to.
2. For each CSV file, choose **Create table**, set the source to **Upload**, select the file, name the table exactly as the file (for example, `fp_orders`), set the schema to **Auto detect** and create the table.
3. Confirm the row counts: 5,011, 200, 42, 214 and 30. If auto-detect reads ZIP codes as numbers, no action is needed: staging casts them to text and restores leading zeros.

### Step 3. Create a service account

In **IAM & Admin**, then **Service Accounts**, create a service account with the roles **BigQuery Data Editor** and **BigQuery Job User**. Add **BigQuery Read Session User** if you run the dbt Fusion engine (dbt v2). Create a JSON key and keep it outside the repository.

### Step 4a. Run with dbt Cloud

1. Create a project, choose BigQuery as the connection, upload the JSON key and set the location to US.
2. Set the development dataset to `metroeats_dbt`.
3. Connect this repository, or your fork of it.
4. Open Studio and run `dbt build`.

### Step 4b. Run with dbt Core

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install dbt-bigquery
```

Create `~/.dbt/profiles.yml`. The profile name `default` matches `profile: default` in `dbt_project.yml`.

```yaml
default:
  target: dev
  outputs:
    dev:
      type: bigquery
      method: service-account
      keyfile: /absolute/path/to/your-key.json
      project: your-gcp-project-id
      dataset: metroeats_dbt
      location: US
      threads: 4
```

Then confirm the connection and build the project:

```bash
dbt debug
dbt build
```

### Step 5. Check the result

`dbt build` should report 83 passing nodes. The following query should then return 5,008 order lines, 2,600 orders, 40 restaurants, 6 order profiles and 200 customer rows:

```sql
SELECT 'fct_order_lines' AS model, COUNT(*) AS row_count FROM metroeats_dbt.fct_order_lines
UNION ALL SELECT 'fct_orders', COUNT(*) FROM metroeats_dbt.fct_orders
UNION ALL SELECT 'dim_restaurant', COUNT(*) FROM metroeats_dbt.dim_restaurant
UNION ALL SELECT 'dim_order_profile', COUNT(*) FROM metroeats_dbt.dim_order_profile
UNION ALL SELECT 'dim_customer', COUNT(*) FROM metroeats_dbt.dim_customer;
```

### Step 6. Reproduce the Type 2 change (optional)

```sql
UPDATE final_project.fp_customers
SET loyalty_tier = 'Silver'
WHERE customer_id = 12;
```

Run `dbt snapshot`, then `dbt build`. `dim_customer` then holds 201 rows: customer 12's Bronze version closes on the day before the run (in UTC), a Silver version is current from the run date, and all 59 of the customer's order lines stay on the Bronze version. Setting the tier back to Bronze opens a third version; it does not delete the history.

### Step 7. Run the analytical queries and connect the dashboard

- `sql/MetroEats_M3_Analytical_Queries.sql` reads the dataset `metroeats_dbt`; change the dataset name if yours differs.
- In Tableau Desktop, choose **Google BigQuery**, sign in, select your project and the dataset `metroeats_dbt`, and relate `fct_order_lines` to `dim_date`, `dim_restaurant`, `dim_customer` and `dim_order_profile` on their keys. For the loyalty view, add a second BigQuery data source with Query 3 as Custom SQL, without its final semicolon.

## 11. Milestone trail

| Milestone | Deliverable | Decisions carried into this repository |
| --- | --- | --- |
| 1 | Data profiling and normalization to third normal form | Tukey fence for quantity; NULL means "not recorded"; normalization removes the update anomaly in which 83 rows kept a restaurant's old name and 1 took the new one |
| 2 | Ten analytical queries and a normalized-versus-denormalized comparison | Evolution Note #1: merge the duplicate restaurants, store tip at order grain, track driver status as a changing attribute, source every dimension from a master table |
| 3 | Star schema, dbt pipeline and Type 2 demonstration | Evolution Note #2: line grain with an order-grain companion fact, check-strategy snapshots and 60 tests |
| 4 | Tableau dashboard, this README and the recorded presentation | Milestone 3 feedback applied: the `order_line_key` test annotation corrected, `assert_no_export_copies` added and `order_datetime` relabelled as a timestamp. Highlighted insight: the loyalty tier does not drive reorder behaviour |

## 12. AI use and references

Claude (Anthropic, 2026) assisted with drafting the dbt models, tests, ERD code and this documentation. I ran and verified every model, test and query in my own dbt Cloud project and BigQuery dataset.

- Anthropic. (2026). *Claude* [Large language model]. https://claude.ai
- dbt Labs. (2026). *dbt documentation*. https://docs.getdbt.com
- Kimball, R., & Ross, M. (2013). *The data warehouse toolkit: The definitive guide to dimensional modeling* (3rd ed.). Wiley.
- Tukey, J. W. (1977). *Exploratory data analysis*. Addison-Wesley.
