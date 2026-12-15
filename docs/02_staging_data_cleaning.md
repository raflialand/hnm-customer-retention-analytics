# H&M Retail Analytics — Step 2: Staging & Data Cleaning (`stg` Schema)

**Database:** PostgreSQL (via DBeaver)  
**Source Schema:** `public` (untouched raw tables)  
**Target Schema:** `stg` (cleaned, standardized tables ready for `dwh` Star Schema modeling)

---

## 1. Architecture & Design Principles

Following a Medallion ETL pattern, the `stg` layer isolates all data-cleaning logic from both the raw source tables (`public`) and the analytical Star Schema (`dwh`):

- **Non-destructive:** `public.*` tables remain untouched as an auditable raw backup.
- **Idempotent:** Each table uses `DROP TABLE IF EXISTS ...; CREATE TABLE ... AS` so the script can be re-run cleanly at any time.
- **Audit-driven:** Every type cast, null replacement, and engineered key directly reflects findings verified in Step 1 (`01_data_quality_audit.md`).

---

## 2. Table-by-Table Transformations

### 2.1 `stg.stg_customers` (`68,599` rows)

| Source Column (`public.hm_customers_sample`) | Target Column (`stg.stg_customers`) | Target Type | Transformation & Rationale |
| :--- | :--- | :--- | :--- |
| `customer_id` (`varchar(64)`) | `customer_id` | `text` | `TRIM(customer_id)` to remove any accidental whitespace |
| `fn` (`float4`) | `is_fn_subscribed` | `bool` | `COALESCE(fn = 1, FALSE)` — audit confirmed only `1` or `NULL`, making boolean conversion lossless |
| `active` (`float4`) | `is_active_communicator` | `bool` | `COALESCE(active = 1, FALSE)` — audit confirmed `active = 1` is a strict subset of `fn = 1` |
| `club_member_status` (`varchar(50)`) | `club_member_status` | `text` | `COALESCE(NULLIF(UPPER(TRIM(...)), ''), 'UNKNOWN')` — maps `301` missing rows to `'UNKNOWN'` |
| `fashion_news_frequency` (`varchar(50)`) | `fashion_news_frequency` | `text` | Standardized mixed casing (`NONE` / `NULL` → `'None'`, `Regularly` → `'Regularly'`, `Monthly` → `'Monthly'`) |
| `age` (`float4`) | `age` | `int4` | Cast to `INT` while preserving `827` `NULL`s so average/median age metrics are not skewed |
| *(derived from `age`)* | `age_group` | `text` | Clean BI brackets: `<18`, `18-24`, `25-34`, `35-44`, `45-54`, `55-64`, `65+` (absorbs valid 80–99 tail), and `Unknown` |
| `postal_code` (`varchar(64)`) | `postal_code` | `text` | `TRIM(postal_code)` |

---

### 2.2 `stg.stg_articles` (`76,863` rows)

- **Column Pruning (25 → 14 columns):** Removed redundant internal numeric ID columns (e.g., `product_type_no`, `colour_group_code`, `department_no`, `garment_group_no`) and retained the 14 human-readable product hierarchy, color, and description attributes needed for merchandising dashboards.
- **Text Trimming & Null Handling:** Applied `TRIM(...)` across all descriptive text columns and mapped `296` missing `detail_desc` rows to `'Unknown'`.

| Column Group | Retained Columns (`stg.stg_articles`) | Types |
| :--- | :--- | :--- |
| **Keys** | `article_id`, `product_code` | `int4`, `int4` |
| **Product Hierarchy** | `index_group_name`, `index_name`, `section_name`, `department_name`, `garment_group_name`, `product_group_name`, `product_type_name`, `prod_name` | `text` |
| **Visual Attributes** | `graphical_appearance_name`, `colour_group_name`, `perceived_colour_master_name` | `text` |
| **Description** | `detail_desc` (`NULL`/blank → `'Unknown'`) | `text` |

---

### 2.3 `stg.stg_transactions` (`1,568,256` rows)

- **No Row Deduplication:** Retained all `145,804` repeated rows because they represent multi-unit item purchases in H&M's schema (which lacks a `quantity` column).

| Source Column (`public.hm_transactions_sample`) | Target Column (`stg.stg_transactions`) | Target Type | Transformation & Rationale |
| :--- | :--- | :--- | :--- |
| *(engineered)* | `transaction_id` | `int8` | `ROW_NUMBER() OVER (ORDER BY t_dat, customer_id, sales_channel_id, article_id)` — surrogate primary key |
| *(engineered)* | `basket_id` | `int8` | `DENSE_RANK() OVER (ORDER BY t_dat, customer_id, sales_channel_id)` — synthetic order/trip ID for AOV & Market Basket Analysis |
| `t_dat` (`date`) | `transaction_date` | `date` | Renamed for clarity |
| `customer_id` (`varchar(64)`) | `customer_id` | `text` | `TRIM(customer_id)` |
| `article_id` (`int4`) | `article_id` | `int4` | Kept as `int4` to match `stg_articles.article_id` |
| `price` (`float8`) | `raw_price` | `numeric(10, 6)` | Converted from floating-point to exact fixed-point decimal |
| *(derived from `price`)* | `est_price_usd` | `numeric` | `ROUND((price * 590)::NUMERIC, 2)` — unscales normalized prices into estimated USD retail prices |
| `sales_channel_id` (`int4`) | `sales_channel_id` | `int4` | Verified strictly `{1, 2}` |

---

## 3. Reproducible Staging SQL Script

```sql
-- ============================================================================
-- STEP 2: CREATE stg SCHEMA & CLEANED TABLES
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS stg;

-- 1. CLEANED CUSTOMERS
DROP TABLE IF EXISTS stg.stg_customers;

CREATE TABLE stg.stg_customers AS
WITH cleaned_customers AS (
    SELECT
        TRIM(customer_id) AS customer_id,
        COALESCE(fn = 1, FALSE) AS is_fn_subscribed,
        COALESCE(active = 1, FALSE) AS is_active_communicator,
        COALESCE(NULLIF(UPPER(TRIM(club_member_status)), ''), 'UNKNOWN') AS club_member_status,
        CASE UPPER(TRIM(COALESCE(fashion_news_frequency, '')))
            WHEN 'REGULARLY' THEN 'Regularly'
            WHEN 'MONTHLY'   THEN 'Monthly'
            ELSE 'None'
        END AS fashion_news_frequency,
        age::INT AS age,
        CASE
            WHEN age IS NULL           THEN 'Unknown'
            WHEN age < 18              THEN '<18'
            WHEN age BETWEEN 18 AND 24 THEN '18-24'
            WHEN age BETWEEN 25 AND 34 THEN '25-34'
            WHEN age BETWEEN 35 AND 44 THEN '35-44'
            WHEN age BETWEEN 45 AND 54 THEN '45-54'
            WHEN age BETWEEN 55 AND 64 THEN '55-64'
            ELSE '65+'
        END AS age_group,
        TRIM(postal_code) AS postal_code
    FROM public.hm_customers_sample
)
SELECT * FROM cleaned_customers;


-- 2. CLEANED ARTICLES
DROP TABLE IF EXISTS stg.stg_articles;

CREATE TABLE stg.stg_articles AS
WITH cleaned_articles AS (
    SELECT
        article_id,
        product_code,
        TRIM(prod_name) AS prod_name,
        TRIM(product_type_name) AS product_type_name,
        TRIM(product_group_name) AS product_group_name,
        TRIM(graphical_appearance_name) AS graphical_appearance_name,
        TRIM(colour_group_name) AS colour_group_name,
        TRIM(perceived_colour_master_name) AS perceived_colour_master_name,
        TRIM(department_name) AS department_name,
        TRIM(index_name) AS index_name,
        TRIM(index_group_name) AS index_group_name,
        TRIM(section_name) AS section_name,
        TRIM(garment_group_name) AS garment_group_name,
        COALESCE(NULLIF(TRIM(detail_desc), ''), 'Unknown') AS detail_desc
    FROM public.hm_articles_sample
)
SELECT * FROM cleaned_articles;


-- 3. CLEANED TRANSACTIONS
DROP TABLE IF EXISTS stg.stg_transactions;

CREATE TABLE stg.stg_transactions AS
WITH cleaned_transactions AS (
    SELECT
        ROW_NUMBER() OVER (
            ORDER BY t_dat, customer_id, sales_channel_id, article_id
        ) AS transaction_id,
        DENSE_RANK() OVER (
            ORDER BY t_dat, customer_id, sales_channel_id
        ) AS basket_id,
        t_dat AS transaction_date,
        TRIM(customer_id) AS customer_id,
        article_id,
        price::NUMERIC(10, 6) AS raw_price,
        ROUND((price * 590)::NUMERIC, 2) AS est_price_usd,
        sales_channel_id
    FROM public.hm_transactions_sample
)
SELECT * FROM cleaned_transactions;


-- 4. POST-CLEANING VERIFICATION
SELECT 'stg_customers' AS table_name, COUNT(*) AS row_count FROM stg.stg_customers
UNION ALL
SELECT 'stg_articles', COUNT(*) FROM stg.stg_articles
UNION ALL
SELECT 'stg_transactions', COUNT(*) FROM stg.stg_transactions;
```

---

## 4. Verification Status & Next Step

- **Schema Verified in DBeaver:** All 3 tables (`stg_customers`, `stg_articles`, `stg_transactions`) built cleanly with expected data types (`bool`, `int4`, `int8`, `date`, `numeric(10, 6)`, `text`) and zero row loss from `public`.
- **Next Step:** Promote `stg` into the 5-table **`dwh` Star Schema** (`dim_customers`, `dim_articles`, `dim_date`, `dim_sales_channel`, `fact_sales`) with Primary Keys, Foreign Keys, and query performance indexes.
