# H&M Retail Analytics — Step 1: Data Quality Audit

**Database:** PostgreSQL (via DBeaver)  
**Source Schema:** `public` (raw 5% customer-sampled tables)  
**Purpose:** Profile row counts, primary key uniqueness, duplicates, missing values, numeric/date ranges, categorical consistency, logical dependencies, and referential integrity before writing any cleaning or transformation rules.

---

## 1. Executive Summary of Audit Findings

| Audit Dimension | Scope | Key Finding | Status / Cleaning Decision |
| :--- | :--- | :--- | :--- |
| **Row Counts & PKs** | All 3 tables | `68,599` customers, `76,863` articles (`0` duplicate PKs); `1,568,256` transactions (no natural PK) | Safe for PKs on dimensions; generate surrogate `transaction_id` in `stg` |
| **Exact Transaction Repeats** | `hm_transactions_sample` | `125,201` repeated combinations (`145,804` extra rows / ~9.3%); max `48` units same item/day | **Retain all rows** (multi-unit purchases; H&M has no `quantity` column) |
| **Missing Values** | All 3 tables | `0` nulls in transactions; `296` missing `detail_desc` in articles; sparse `fn`/`active` flags & `1.21%` null `age` in customers | Cast flags to `BOOLEAN`, keep `age` `NULL` with `'Unknown'` bucket, fill text defaults |
| **Numeric & Date Outliers** | `age`, `t_dat`, `price` | `age` 16–99 (`0` invalid, smooth upper tail); `t_dat` 2018-09-20 to 2020-09-22; `price * 590` $0.17–$299.00 (`0` ≤ 0) | Right-skewed valid data; keep all rows, bucket `65+`, report medians alongside means |
| **Categorical & Logic** | `club_member_status`, `fashion_news_frequency`, `fn`/`active`, `sales_channel_id` | Mixed casing in newsletter frequency (`NONE` vs. `Regularly`/`Monthly`); `0` rows with `active = 1` & `fn IS NULL`; channels strictly `1` & `2` | Standardize casing and map `NULL`s to `'UNKNOWN'` / `'None'` |
| **Referential Integrity** | Transactions → Customers & Articles | `0` orphan `customer_id`s, `0` orphan `article_id`s | 100% join-safe for `dwh` Foreign Key constraints |

---

## 2. Detailed Check-by-Check Results

### Check 1: Row Counts & Primary Key Uniqueness

| Table | Total Rows | Unique Keys | Duplicate Keys | Notes |
| :--- | ---: | ---: | ---: | :--- |
| `public.hm_customers_sample` | 68,599 | 68,599 | 0 | `customer_id` is 100% unique |
| `public.hm_articles_sample` | 76,863 | 76,863 | 0 | `article_id` is 100% unique |
| `public.hm_transactions_sample` | 1,568,256 | N/A | N/A | ~22.9 purchased items per customer; no natural PK column |

---

### Check 2: Exact Duplicate Check in Transactions

Grouping across all five columns `(t_dat, customer_id, article_id, price, sales_channel_id)` with `HAVING COUNT(*) > 1`:

| Metric | Value |
| :--- | ---: |
| Repeated Combinations | 125,201 |
| Extra Rows (`SUM(occurrences - 1)`) | 145,804 (~9.30% of transactions) |
| Max Units of Same Item on One Day | 48 |

**Analytical Decision:** Retain all `1,568,256` rows. H&M's raw transaction schema has no `quantity` column, so purchasing multiple units of the same SKU (or ordering multiple sizes online to try on) is recorded as identical rows. Running `SELECT DISTINCT` would silently erase ~9.3% of real revenue and unit volume. The 48-unit maximum is noted as a potential bulk/reseller purchase for downstream exploratory inspection.

---

### Check 3: Missing Values (`NULL`s & Blank Strings)

#### 3a. `public.hm_customers_sample` (`68,599` rows)
| Column | Missing Count | % of Rows | Planned Handling |
| :--- | ---: | ---: | :--- |
| `fn` | 44,904 | 65.46% | Sparse opt-in flag (`1` or `NULL`) → cast to `BOOLEAN` (`FALSE`) |
| `active` | 45,549 | 66.40% | Sparse opt-in flag (`1` or `NULL`) → cast to `BOOLEAN` (`FALSE`) |
| `club_member_status` | 301 | 0.44% | Replace with `'UNKNOWN'` |
| `fashion_news_frequency` | 809 | 1.18% | Replace with `'None'` |
| `age` | 827 | 1.21% | Keep numeric `age` as `NULL`; label `age_group` as `'Unknown'` |
| `postal_code` | 0 | 0.00% | Complete |

#### 3b. `public.hm_transactions_sample` (`1,568,256` rows)
- `0` missing values across all 5 columns (`t_dat`, `customer_id`, `article_id`, `price`, `sales_channel_id`).

#### 3c. `public.hm_articles_sample` (`76,863` rows)
- `prod_name`: `0` missing.
- `detail_desc`: `296` missing (`0.39%`) → replace with `'Unknown'`.

---

### Check 4: Outliers & Numeric / Date Range Validation

#### 4a. Customer Age Distribution (`hm_customers_sample`)
| Min | P01 | Median (P50) | P99 | Max | Suspicious (`< 13` or `> 100`) |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 16 | 18 | 32 | 71 | 99 | 0 |

**Upper-Tail Verification (`age >= 80`):** To confirm ages 80–99 were not caused by fake signup birthdates (e.g., an artificial spike at `99`), we inspected exact counts by age:

| Age | 80 | 81 | 82 | 83 | 84 | 85 | 87 | 88 | 89 | 90 | 92 | 93 | 98 | 99 | **Total** |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| **Customers** | 23 | 10 | 14 | 7 | 5 | 4 | 2 | 5 | 2 | 1 | 1 | 1 | 1 | 1 | **77 (0.11%)** |

The counts taper smoothly down to `1` customer at age `99`—confirming valid, right-skewed demographic data rather than dirty placeholders. All rows are retained and grouped into a `65+` bracket in `age_group`.

#### 4b. Transaction Dates & Prices (`hm_transactions_sample`)
| Metric | Result |
| :--- | :--- |
| Date Range (`t_dat`) | `2018-09-20` to `2020-09-22` (2-year window spanning Pre-COVID & COVID-19) |
| Non-Positive Prices (`price <= 0`) | `0` |
| Min Estimated USD (`price * 590`) | `$0.17` (clearance accessory / bag) |
| Median Estimated USD | `$14.99` |
| 99th Percentile Estimated USD | `$59.49` |
| Max Estimated USD | `$299.00` |

Both `age` and `price` are **right-skewed** (not normally distributed), so dashboards will report medians alongside averages. The `$14.99` median and `$299.00` max validate the `590` price scaling factor against realistic H&M retail price points.

---

### Check 5: Categorical & Logical Column Validation

#### 5a. `club_member_status` × `fashion_news_frequency`
| `club_member_status` | `fashion_news_frequency` | Customers |
| :--- | :--- | ---: |
| `ACTIVE` | `NONE` | 39,540 |
| `ACTIVE` | `Regularly` | 23,429 |
| `PRE-CREATE` | `NONE` | 4,266 |
| `ACTIVE` | `NULL` | 604 |
| `PRE-CREATE` | `Regularly` | 287 |
| `NULL` | `NONE` | 196 |
| `PRE-CREATE` | `NULL` | 115 |
| `NULL` | `NULL` | 90 |
| `ACTIVE` | `Monthly` | 30 |
| `LEFT CLUB` | `NONE` | 26 |
| `NULL` | `Regularly` | 15 |
| `PRE-CREATE` | `Monthly` | 1 |

- No typos found; `fashion_news_frequency` has mixed casing (`NONE` vs. `Regularly` / `Monthly`) that will be standardized in `stg`.

#### 5b. Logical Dependency (`fn` vs. `active`)
| `fn` | `active` | Customers | Interpretation |
| :--- | :--- | ---: | :--- |
| `NULL` | `NULL` | 44,904 | Not subscribed to Fashion News |
| `1` | `1` | 23,050 | Subscribed and actively receiving communications |
| `1` | `NULL` | 645 | Subscribed to Fashion News, not marked active |
| `NULL` | `1` | **0** | No logical violations (`active` is a strict subset of `fn`) |

#### 5c. Sales Channel Domain (`sales_channel_id`)
| `sales_channel_id` | Meaning | Transactions | Share of Total |
| :---: | :--- | ---: | ---: |
| `1` | In-Store | 471,125 | 30.04% |
| `2` | Online | 1,097,131 | 69.96% |

- Zero invalid channel IDs outside `{1, 2}`.

---

### Check 6: Referential Integrity (Orphan Key Check)

| Check | Orphan Count | Result |
| :--- | ---: | :--- |
| Transactions missing matching `customer_id` | 0 | Passed |
| Transactions missing matching `article_id` | 0 | Passed |

---

## 3. Reproducible Audit SQL Script

```sql
-- 1. Row counts & PK uniqueness
SELECT 'hm_customers_sample' AS table_name,
       COUNT(*) AS total_rows,
       COUNT(DISTINCT customer_id) AS unique_keys,
       COUNT(*) - COUNT(DISTINCT customer_id) AS duplicate_keys
FROM public.hm_customers_sample
UNION ALL
SELECT 'hm_articles_sample', COUNT(*), COUNT(DISTINCT article_id), COUNT(*) - COUNT(DISTINCT article_id)
FROM public.hm_articles_sample
UNION ALL
SELECT 'hm_transactions_sample', COUNT(*), NULL, NULL
FROM public.hm_transactions_sample;

-- 2. Exact duplicate check in transactions
WITH duplicate_tx AS (
    SELECT t_dat, customer_id, article_id, price, sales_channel_id, COUNT(*) AS row_occurrences
    FROM public.hm_transactions_sample
    GROUP BY t_dat, customer_id, article_id, price, sales_channel_id
    HAVING COUNT(*) > 1
)
SELECT COUNT(*) AS repeated_combinations,
       COALESCE(SUM(row_occurrences - 1), 0) AS extra_rows,
       MAX(row_occurrences) AS max_units_same_item_day
FROM duplicate_tx;

-- 3. Missing values (customers, transactions, articles)
SELECT COUNT(*) AS total_customers,
       COUNT(*) FILTER (WHERE fn IS NULL) AS null_fn,
       COUNT(*) FILTER (WHERE active IS NULL) AS null_active,
       COUNT(*) FILTER (WHERE club_member_status IS NULL OR TRIM(club_member_status) = '') AS missing_club_status,
       COUNT(*) FILTER (WHERE fashion_news_frequency IS NULL OR TRIM(fashion_news_frequency) = '') AS missing_news_freq,
       COUNT(*) FILTER (WHERE age IS NULL) AS null_age,
       ROUND(100.0 * COUNT(*) FILTER (WHERE age IS NULL) / NULLIF(COUNT(*), 0), 2) AS pct_null_age,
       COUNT(*) FILTER (WHERE postal_code IS NULL OR TRIM(postal_code) = '') AS missing_postal_code
FROM public.hm_customers_sample;

SELECT COUNT(*) AS total_transactions,
       COUNT(*) FILTER (WHERE t_dat IS NULL) AS null_date,
       COUNT(*) FILTER (WHERE customer_id IS NULL OR TRIM(customer_id) = '') AS missing_customer_id,
       COUNT(*) FILTER (WHERE article_id IS NULL) AS null_article_id,
       COUNT(*) FILTER (WHERE price IS NULL) AS null_price,
       COUNT(*) FILTER (WHERE sales_channel_id IS NULL) AS null_channel
FROM public.hm_transactions_sample;

SELECT COUNT(*) AS total_articles,
       COUNT(*) FILTER (WHERE prod_name IS NULL OR TRIM(prod_name) = '') AS missing_prod_name,
       COUNT(*) FILTER (WHERE detail_desc IS NULL OR TRIM(detail_desc) = '') AS missing_detail_desc
FROM public.hm_articles_sample;

-- 4. Outliers & ranges (age, dates, prices)
SELECT MIN(age) AS min_age,
       PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY age) AS p01_age,
       PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY age) AS median_age,
       PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY age) AS p99_age,
       MAX(age) AS max_age,
       COUNT(*) FILTER (WHERE age < 13 OR age > 100) AS suspicious_age_count
FROM public.hm_customers_sample;

SELECT age, COUNT(*) AS customer_count
FROM public.hm_customers_sample
WHERE age >= 80
GROUP BY age
ORDER BY age;

SELECT MIN(t_dat) AS min_date,
       MAX(t_dat) AS max_date,
       COUNT(*) FILTER (WHERE price <= 0) AS non_positive_prices,
       ROUND((MIN(price) * 590)::NUMERIC, 2) AS min_est_usd,
       ROUND((PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY price) * 590)::NUMERIC, 2) AS median_est_usd,
       ROUND((PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY price) * 590)::NUMERIC, 2) AS p99_est_usd,
       ROUND((MAX(price) * 590)::NUMERIC, 2) AS max_est_usd
FROM public.hm_transactions_sample;

-- 5. Categorical & logical validation
SELECT club_member_status, fashion_news_frequency, COUNT(*) AS customer_count
FROM public.hm_customers_sample
GROUP BY club_member_status, fashion_news_frequency
ORDER BY customer_count DESC;

SELECT fn, active, COUNT(*) AS customer_count
FROM public.hm_customers_sample
GROUP BY fn, active
ORDER BY customer_count DESC;

SELECT sales_channel_id,
       COUNT(*) AS tx_count,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_total
FROM public.hm_transactions_sample
GROUP BY sales_channel_id
ORDER BY sales_channel_id;

-- 6. Referential integrity
WITH orphan_check AS (
    SELECT COUNT(*) FILTER (WHERE c.customer_id IS NULL) AS orphan_customers,
           COUNT(*) FILTER (WHERE a.article_id IS NULL) AS orphan_articles
    FROM public.hm_transactions_sample AS t
    LEFT JOIN public.hm_customers_sample AS c ON t.customer_id = c.customer_id
    LEFT JOIN public.hm_articles_sample AS a ON t.article_id = a.article_id
)
SELECT orphan_customers, orphan_articles FROM orphan_check;
```
