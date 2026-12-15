# H&M Retail Analytics — Step 4: Analytics Mart Layer (`mart` Schema)

**Database:** PostgreSQL (via DBeaver)  
**Source Schema:** `dwh` (5-table Star Schema)  
**Target Schema:** `mart` (3 pre-aggregated, dashboard-ready summary tables)

---

## 1. Purpose & Modeling Architecture

While `dwh` provides a normalized Star Schema for general slicing and dicing, metrics like **RFM quintile scoring**, **inter-purchase cadence**, and **monthly cohort retention** are computationally heavy and cumbersome to maintain in BI calculated fields (DAX / Tableau).

The `mart` schema pre-computes these analytical tables directly in PostgreSQL:

- **Intentionally Standalone Tables (No Inter-Mart Foreign Keys):** Each `mart` table is a denormalized presentation table built at a **different analytical grain** (1 row per customer vs. 1 row per cohort-month vs. 1 row per month-channel-category). Linking them directly via Foreign Keys would introduce Many-to-Many (*fan-out*) relationships and double-count revenue or customer counts. In Power BI or Tableau, each `mart` table powers its dedicated dashboard views, while cross-dimensional slicing uses `dwh`.

### Verified Table Summary & Row Counts

| Table | Primary Key | Grain | Verified Row Count | Supported Business Questions |
| :--- | :--- | :--- | ---: | :--- |
| **`mart.mart_customer_rfm`** | `customer_id` | 1 row per transacting customer | 68,154 | BQ1 (RFM & Demographics), BQ3 (CRM Lift), BQ4 (Omnichannel CLV) |
| **`mart.mart_monthly_retention`** | `(cohort_month, month_number)` | 1 row per cohort month × month offset (`0`–`24`) | 325 | BQ2 (Cohort Retention Heatmap) |
| **`mart.mart_monthly_channel_category`** | *(summary table)* | 1 row per `year_month` × `channel_name` × `index_group_name` × `product_group_name` | 2,215 | BQ4 (COVID-19 Channel Shift & Merchandising) |

> **Reconciliation Note (`68,599` vs. `68,154` customers):** `dwh.dim_customers` contains `68,599` registered customers, while `mart.mart_customer_rfm` contains `68,154` transacting customers—a verified difference of **`445` accounts (`0.65%`)** with zero purchases during the 2018–2020 window.

---

## 2. Table Designs & Analytical Logic

### 2.1 `mart.mart_customer_rfm`
Combines customer-level behavioral aggregations, inter-purchase cadence, RFM scoring, and CRM/demographic attributes:

- **Snapshot Date:** Dynamically anchored to `MAX(transaction_date)` (`2020-09-22`).
- **RFM Metrics & `NTILE(5)` Scoring:**
  - **Recency (`R`):** `snapshot_date - MAX(transaction_date)` → `NTILE(5) OVER (ORDER BY recency_days DESC)` (fewer days = higher score `5`).
  - **Frequency (`F`):** `COUNT(DISTINCT basket_id)` → `NTILE(5) OVER (ORDER BY frequency ASC, monetary_usd ASC)` (monetary tie-breaker).
  - **Monetary (`M`):** `SUM(est_price_usd)` → `NTILE(5) OVER (ORDER BY monetary_usd ASC)`.
- **Inter-Purchase Cadence (Side-Branch CTE):** Computed on distinct shopping dates (`visit_days`) using `LAG(transaction_date)` to avoid `0`-day gaps from multi-item baskets, then aggregated to `avg_days_between_visits` and `median_days_between_visits` (`NULL` for one-time buyers via `LEFT JOIN`).
- **Omnichannel Classification (`channel_segment`):** Customers buying in both channels (`COUNT(DISTINCT sales_channel_id) = 2`) are labeled `'Omnichannel'`; single-channel shoppers are `'In-Store Only'` or `'Online Only'`.

#### RFM Segment Rules & Verified Distribution

| RFM Segment | Scoring Rule | Customers | % Customers | Total Est. Revenue (USD) | % Revenue | Avg CLV (USD) |
| :--- | :--- | ---: | ---: | ---: | ---: | ---: |
| **Champions** | `R >= 4, F >= 4, M >= 4` | 16,861 | 24.74% | $17,081,064.13 | 66.38% | $1,013.05 |
| **Loyal Customers** | `R >= 3, F >= 4` | 7,102 | 10.42% | $3,303,566.26 | 12.84% | $465.16 |
| **At-Risk** | `R <= 2, F >= 3` | 9,312 | 13.66% | $2,518,376.92 | 9.79% | $270.44 |
| **Hibernating / Lost** | `R <= 2, F <= 2` | 17,950 | 26.34% | $993,204.79 | 3.86% | $55.33 |
| **Need Attention** | `R = 3, F <= 3` | 8,558 | 12.56% | $902,804.35 | 3.51% | $105.49 |
| **Potential Loyalists** | `R >= 4, F IN (2, 3)` | 5,328 | 7.82% | $768,098.80 | 2.99% | $144.16 |
| **New Customers** | `R >= 4, frequency = 1` | 3,043 | 4.46% | $163,364.55 | 0.63% | $53.69 |

**Early Portfolio Insights from RFM:**
- **Pareto Concentration:** **Champions + Loyal Customers** represent **`35.16%`** of active shoppers yet generate **`79.22%`** of total revenue (`$20.38M`).
- **Primary Win-Back Target:** **At-Risk** customers (`9,312` shoppers / `13.66%`) represent **`$2.52M` (`9.79%`)** in historical spend with an average CLV of `$270.44`—making them the highest-ROI target for win-back campaigns.
- **Ad-Spend Efficiency:** **Hibernating / Lost** is the largest segment by headcount (`26.34%`) but contributes only `3.86%` of revenue (`$55.33` avg CLV).

---

### 2.2 `mart.mart_monthly_retention`
Tracks monthly acquisition cohorts (`DATE_TRUNC('month', MIN(transaction_date))`) across `month_number` (`0` to `24`) using `AGE(activity_month, cohort_month)` for exact calendar-month offsets. Forms a complete 25-month retention triangle (`25 × 26 / 2 = 325` rows) with `cohort_size`, `retained_customers`, and `retention_rate_pct`.

---

### 2.3 `mart.mart_monthly_channel_category`
Aggregates `dwh.fact_sales` joined to `dim_date`, `dim_sales_channel`, and `dim_articles` into `2,215` monthly rows segmented by `covid_period` (`Pre-COVID` vs. `COVID-19`), `channel_name`, `index_group_name`, and `product_group_name`—storing `total_items`, `total_baskets`, `active_customers`, `total_revenue_usd`, `avg_item_price_usd`, and `avg_discount_pct`.

---

## 3. Reproducible `mart` SQL Script

```sql
-- ============================================================================
-- STEP 4: BUILD mart LAYER (RFM, COHORT RETENTION, CHANNEL & CATEGORY SUMMARY)
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS mart;

DROP TABLE IF EXISTS mart.mart_customer_rfm;
DROP TABLE IF EXISTS mart.mart_monthly_retention;
DROP TABLE IF EXISTS mart.mart_monthly_channel_category;

-- 1. MART_CUSTOMER_RFM (1 row per transacting customer)
CREATE TABLE mart.mart_customer_rfm AS
WITH snapshot AS (
    SELECT MAX(transaction_date) AS snapshot_date
    FROM dwh.fact_sales
),
visit_days AS (
    SELECT DISTINCT
        customer_id,
        transaction_date
    FROM dwh.fact_sales
),
visit_gaps AS (
    SELECT
        customer_id,
        transaction_date - LAG(transaction_date) OVER (
            PARTITION BY customer_id
            ORDER BY transaction_date
        ) AS days_since_prev_visit
    FROM visit_days
),
customer_cadence AS (
    SELECT
        customer_id,
        ROUND(AVG(days_since_prev_visit)::NUMERIC, 1) AS avg_days_between_visits,
        ROUND(
            PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY days_since_prev_visit)::NUMERIC,
            1
        ) AS median_days_between_visits
    FROM visit_gaps
    WHERE days_since_prev_visit IS NOT NULL
    GROUP BY customer_id
),
customer_agg AS (
    SELECT
        f.customer_id,
        MIN(f.transaction_date) AS first_purchase_date,
        MAX(f.transaction_date) AS last_purchase_date,
        DATE_TRUNC('month', MIN(f.transaction_date))::DATE AS cohort_month,
        (MAX(s.snapshot_date) - MAX(f.transaction_date))::INT AS recency_days,
        COUNT(DISTINCT f.basket_id)::INT AS frequency,
        COUNT(*)::INT AS total_items,
        SUM(f.est_price_usd)::NUMERIC(12, 2) AS monetary_usd,
        ROUND(
            SUM(f.est_price_usd) / NULLIF(COUNT(DISTINCT f.basket_id), 0),
            2
        )::NUMERIC(10, 2) AS aov_usd,
        ROUND(AVG(f.est_discount_pct), 2)::NUMERIC(5, 2) AS avg_discount_pct,
        (COUNT(DISTINCT f.basket_id) >= 2) AS is_repeat_customer,
        CASE
            WHEN COUNT(DISTINCT f.sales_channel_id) = 2 THEN 'Omnichannel'
            WHEN MAX(f.sales_channel_id) = 1            THEN 'In-Store Only'
            ELSE 'Online Only'
        END AS channel_segment
    FROM dwh.fact_sales AS f
    CROSS JOIN snapshot AS s
    GROUP BY f.customer_id
),
rfm_scored AS (
    SELECT
        ca.*,
        NTILE(5) OVER (ORDER BY ca.recency_days DESC) AS r_score,
        NTILE(5) OVER (ORDER BY ca.frequency ASC, ca.monetary_usd ASC) AS f_score,
        NTILE(5) OVER (ORDER BY ca.monetary_usd ASC) AS m_score
    FROM customer_agg AS ca
)
SELECT
    r.customer_id,
    c.age,
    c.age_group,
    c.age_group_sort,
    c.club_member_status,
    c.is_fn_subscribed,
    c.is_active_communicator,
    c.fashion_news_frequency,
    r.first_purchase_date,
    r.last_purchase_date,
    r.cohort_month,
    r.recency_days,
    r.frequency,
    r.total_items,
    r.monetary_usd,
    r.aov_usd,
    r.avg_discount_pct,
    r.is_repeat_customer,
    r.channel_segment,
    cad.avg_days_between_visits,
    cad.median_days_between_visits,
    r.r_score,
    r.f_score,
    r.m_score,
    (r.r_score::TEXT || r.f_score::TEXT || r.m_score::TEXT) AS rfm_code,
    CASE
        WHEN r.r_score >= 4 AND r.f_score >= 4 AND r.m_score >= 4 THEN 'Champions'
        WHEN r.r_score >= 3 AND r.f_score >= 4                    THEN 'Loyal Customers'
        WHEN r.r_score >= 4 AND r.frequency = 1                   THEN 'New Customers'
        WHEN r.r_score >= 4 AND r.f_score IN (2, 3)               THEN 'Potential Loyalists'
        WHEN r.r_score <= 2 AND r.f_score >= 3                    THEN 'At-Risk'
        WHEN r.r_score = 3  AND r.f_score <= 3                    THEN 'Need Attention'
        ELSE 'Hibernating / Lost'
    END AS rfm_segment
FROM rfm_scored AS r
JOIN dwh.dim_customers AS c
    ON r.customer_id = c.customer_id
LEFT JOIN customer_cadence AS cad
    ON r.customer_id = cad.customer_id;

ALTER TABLE mart.mart_customer_rfm
    ADD CONSTRAINT pk_mart_customer_rfm PRIMARY KEY (customer_id);


-- 2. MART_MONTHLY_RETENTION (Cohort Month x Months Since First Purchase)
CREATE TABLE mart.mart_monthly_retention AS
WITH customer_cohorts AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', MIN(transaction_date))::DATE AS cohort_month
    FROM dwh.fact_sales
    GROUP BY customer_id
),
cohort_activity AS (
    SELECT DISTINCT
        customer_id,
        DATE_TRUNC('month', transaction_date)::DATE AS activity_month
    FROM dwh.fact_sales
),
cohort_index AS (
    SELECT
        cc.cohort_month,
        (
            EXTRACT(YEAR FROM AGE(ca.activity_month, cc.cohort_month)) * 12
            + EXTRACT(MONTH FROM AGE(ca.activity_month, cc.cohort_month))
        )::INT AS month_number,
        COUNT(DISTINCT ca.customer_id)::INT AS retained_customers
    FROM customer_cohorts AS cc
    JOIN cohort_activity AS ca
        ON cc.customer_id = ca.customer_id
    GROUP BY cc.cohort_month, month_number
),
cohort_sizes AS (
    SELECT
        cohort_month,
        retained_customers AS cohort_size
    FROM cohort_index
    WHERE month_number = 0
)
SELECT
    ci.cohort_month,
    TO_CHAR(ci.cohort_month, 'YYYY-MM') AS cohort_label,
    ci.month_number,
    cs.cohort_size,
    ci.retained_customers,
    ROUND(
        100.0 * ci.retained_customers / NULLIF(cs.cohort_size, 0),
        2
    )::NUMERIC(5, 2) AS retention_rate_pct
FROM cohort_index AS ci
JOIN cohort_sizes AS cs
    ON ci.cohort_month = cs.cohort_month
ORDER BY ci.cohort_month, ci.month_number;

ALTER TABLE mart.mart_monthly_retention
    ADD CONSTRAINT pk_mart_monthly_retention PRIMARY KEY (cohort_month, month_number);


-- 3. MART_MONTHLY_CHANNEL_CATEGORY (Monthly x Channel x Product Group)
CREATE TABLE mart.mart_monthly_channel_category AS
SELECT
    d.year_month,
    d.year,
    d.month,
    d.season,
    d.covid_period,
    sc.channel_name,
    a.index_group_name,
    a.product_group_name,
    COUNT(*)::INT AS total_items,
    COUNT(DISTINCT f.basket_id)::INT AS total_baskets,
    COUNT(DISTINCT f.customer_id)::INT AS active_customers,
    SUM(f.est_price_usd)::NUMERIC(12, 2) AS total_revenue_usd,
    ROUND(AVG(f.est_price_usd), 2)::NUMERIC(10, 2) AS avg_item_price_usd,
    ROUND(AVG(f.est_discount_pct), 2)::NUMERIC(5, 2) AS avg_discount_pct
FROM dwh.fact_sales AS f
JOIN dwh.dim_date AS d
    ON f.date_key = d.date_key
JOIN dwh.dim_sales_channel AS sc
    ON f.sales_channel_id = sc.sales_channel_id
JOIN dwh.dim_articles AS a
    ON f.article_id = a.article_id
GROUP BY
    d.year_month,
    d.year,
    d.month,
    d.season,
    d.covid_period,
    sc.channel_name,
    a.index_group_name,
    a.product_group_name;


-- 4. VERIFY ROW COUNTS & PREVIEW RFM SEGMENTS
SELECT 'mart_customer_rfm' AS table_name, COUNT(*) AS row_count FROM mart.mart_customer_rfm
UNION ALL
SELECT 'mart_monthly_retention', COUNT(*) FROM mart.mart_monthly_retention
UNION ALL
SELECT 'mart_monthly_channel_category', COUNT(*) FROM mart.mart_monthly_channel_category;

SELECT
    rfm_segment,
    COUNT(*) AS customer_count,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_customers,
    SUM(monetary_usd) AS total_revenue_usd,
    ROUND(100.0 * SUM(monetary_usd) / SUM(SUM(monetary_usd)) OVER (), 2) AS pct_revenue,
    ROUND(AVG(monetary_usd), 2) AS avg_clv_usd
FROM mart.mart_customer_rfm
GROUP BY rfm_segment
ORDER BY total_revenue_usd DESC;
```

---

## 4. Verification Status & Next Step

- **Verified in DBeaver:** All 3 `mart` tables built cleanly (`68,154` RFM rows, `325` retention rows, `2,215` monthly channel-category rows) and are ready for BI consumption.
- **Next Step (Step 5 — Dashboarding & Insights):** Connect PostgreSQL (`dwh` + `mart` schemas) to Power BI or Tableau to build the 4-page interactive dashboard and document final findings.
