# H&M Customer Behavior Analytics — Project Summary

This document summarizes the data acquisition, PostgreSQL database setup, ETL framework design, analytical objectives, and business terminology covered for the **H&M Personalized Fashion Recommendations** sample dataset.

---

## 1. Data Acquisition & Sampling Strategy

* **Challenge:** The full Kaggle dataset is ~35 GB because it includes 105,000+ product JPEG images that are unnecessary for tabular customer behavior analysis.
* **Solution:** Used **Google Colab** with `kagglehub` to download only the three tabular CSV files (`customers.csv`, `transactions_train.csv`, and `articles.csv`), skipping the images.
* **Sampling Method:** Sampled **5% of unique `customer_id`s** (~68,500 customers) and retained **100% of their 2-year transaction history** (~1.5M rows) along with the matching articles.
  * *Why:* Sampling by `customer_id` instead of random rows keeps every shopper's full timeline intact, which is required for accurate repeat-purchase, RFM, and cohort retention analysis.
* **Colab Troubleshooting Notes:**
  * `kagglehub.login()` must be run in its own separate cell before calling `kagglehub.competition_download(...)` to avoid an `UnauthenticatedError`.
  * Exported the 3 lightweight CSVs (`hm_customers_sample.csv`, `hm_transactions_sample.csv`, `hm_articles_sample.csv`) as a compressed `.zip` file.

---

## 2. Dataset Quirks & Price Normalization

* **Excel Display Issue:** Opening the CSVs directly in Excel placed all columns into Column A due to regional delimiter settings (semicolon vs. comma). This does not affect PostgreSQL, Python, Power BI, or Tableau.
* **Anonymized Hashes:** `customer_id` and `postal_code` are 64-character hashed strings for customer privacy.
* **Missing Values:** Consecutive commas (`,,,`) in `hm_customers_sample.csv` represent blank/`NULL` values (commonly in `FN`, `Active`, and `age`).
* **Normalized Prices:** H&M scaled `price` between `0` and `1` by dividing actual prices by **590**.
  * *Workaround:* Multiply `price * 590` to estimate realistic USD retail prices (e.g., `0.50678 * 590 ≈ $299.00`). Relative metrics (growth %, rankings, RFM) remain unchanged either way.

---

## 3. PostgreSQL Import Setup (DBeaver)

### Key Importer & Load Settings
* **Encoding / Delimiter:** `utf-8`, comma (`,`), header at `top`.
* **Null Handling:** Checked **Set empty strings to NULL** so pandas blanks import as true SQL `NULL`s.
* **Sampling:** Increased **Sample rows count** to `5,000` to prevent string-length truncation errors.
* **Performance:** Enabled **Use multi-row value insert (`500`)** with **Do Commit after row insert (`10000`)**.

### Imported Raw Tables (`public` schema)
| Table | Key Columns & Verified PostgreSQL Types | Notes |
| :--- | :--- | :--- |
| **`hm_transactions_sample`** | `t_dat` (`date`), `customer_id` (`varchar(64)`), `article_id` (`int4`), `price` (`float8`), `sales_channel_id` (`int4`) | Used `float8` (PostgreSQL rejects generic `float`). |
| **`hm_customers_sample`** | `customer_id` (`varchar(64)`), `fn` (`float4`), `active` (`float4`), `club_member_status` (`varchar(50)`), `fashion_news_frequency` (`varchar(50)`), `age` (`float4`), `postal_code` (`varchar(64)`) | Renamed `"FN"` and `"Active"` to lowercase `fn` and `active` to avoid case-sensitive quotes. Kept `float4` to safely load pandas decimals with `NULL`s. |
| **`hm_articles_sample`** | `article_id` (`int4`), `prod_name` (`varchar(100)`), `detail_desc` (`varchar(1024)`), plus 22 product hierarchy & color columns | `article_id` matches `int4` in transactions for clean joins. |

### Recommended Post-Import Step (Constraints & Indexes)
Adding Primary Keys (`customer_id`, `article_id`), Foreign Keys on `hm_transactions_sample`, and indexes on `customer_id`, `article_id`, and `t_dat` will connect the tables in the ER diagram and speed up SQL `JOIN` queries.

---

## 4. Planned ETL Framework (Medallion / Star Schema)

Instead of querying raw tables directly, transform the 3 raw tables into a clean **5-table Star Schema** using PostgreSQL schemas:

1. **`raw` (`public`):** Untouched imported tables.
2. **`staging`:** Cleaning layer—casting types, handling `NULL`s, and standardizing text.
3. **`dwh` (Star Schema):** Analytics-ready Fact and Dimension tables.
4. **`mart` (Optional):** Pre-aggregated summary tables (e.g., `mart_customer_rfm`, `mart_monthly_retention`).

### Target Star Schema Design
| Table | Type | Key Transformations |
| :--- | :--- | :--- |
| **`fact_sales`** | Fact | Grain = 1 purchased item. Add surrogate `transaction_id`, foreign keys (`date_key`, `customer_id`, `article_id`, `sales_channel_id`), raw `price`, and `est_price_usd` (`price * 590`). |
| **`dim_customers`** | Dimension | Cast `fn` and `active` to `BOOLEAN`; cast `age` to `INT` and create `age_group` buckets; standardize `fashion_news_frequency` (`None`, `NONE`, `NULL` → `'NONE'`). |
| **`dim_articles`** | Dimension | Preserve product hierarchy (`index_group_name` → `department_name` → `product_group_name` → `product_type_name`), color, garment group, and fill missing `detail_desc` with `'Unknown'`. |
| **`dim_date`** | Dimension | Generate calendar table from `t_dat` (`date_key`, `year`, `quarter`, `month`, `month_name`, `day_of_week`, `is_weekend`, `season`). |
| **`dim_sales_channel`** | Dimension | Lookup table mapping `1` → `'In-Store'` and `2` → `'Online'`. |

---

## 5. Analytical Scope & Main Objective

### Dataset Assessment
* **Strengths:** 3 tables / 37 columns with 2 full years of repeat purchase history and rich product attributes—well suited for customer behavior, retention, and merchandising analytics.
* **Known Limitations:**
  * No COGS/profit margin or explicit discount column (markdown sensitivity can be inferred by comparing paid `price` vs. an article's historical max price).
  * No geographic map (`postal_code` is hashed).
  * No returns, payment methods, delivery times, or customer reviews.
  * No explicit `order_id` (define a basket/order by grouping `customer_id` + `t_dat` + `sales_channel_id`).

### Main Analytical Objective
> **"Increase Customer Retention and Revenue by Identifying High-Value Segments, Drivers of Repeat Purchases, and Omnichannel Buying Behavior (2018–2020)."**

### 4 Supporting Business Questions
1. **RFM & Demographics:** Who are our most valuable (Champions/Loyal) and most At-Risk customers, and which age groups drive revenue?
2. **Cohort Retention:** When do new customers typically drop off, and how many days pass between repeat purchases?
3. **CRM Effectiveness:** Do `active` Club Members and regular Fashion News subscribers spend more or buy more frequently than non-subscribers?
4. **Omnichannel & Merchandising:** How did COVID-19 shift buying from In-Store to Online in 2020, do omnichannel buyers have higher CLV, and which product categories drive repeat visits?

---

## 6. Plain-English Business Glossary

* **Retention vs. Churn:** *Retention* is keeping customers coming back to buy again; *Churn* is when they stop buying and don't return.
* **CRM (Customer Relationship Management):** Tools used to stay connected with shoppers and encourage repeat visits (e.g., `club_member_status` loyalty program and `fashion_news_frequency` newsletters).
* **RFM (Recency, Frequency, Monetary):** Scoring customers by how *recently* they bought, how *frequently* they buy, and how much *money* they spend to group them into segments (e.g., Champions, Loyal, At-Risk).
* **Cohort & Cohort Retention:** A *cohort* is a group of customers who share the same starting point (e.g., first purchase in January 2019). *Cohort retention* tracks what percentage of that group returns in Month 2, Month 3, etc.
* **CLV (Customer Lifetime Value):** The total amount of money a single customer spends across their entire relationship with the store.
* **Omnichannel:** Selling across multiple channels—In-Store (`1`) and Online (`2`). *Omnichannel shoppers* buy from both and typically spend more than single-channel shoppers.
* **Merchandising & Market Basket Analysis:** *Merchandising* is planning and promoting product categories/styles; *Market Basket Analysis* identifies which items are frequently bought together in the same shopping trip.
* **Win-back Promo:** A targeted discount or email sent to At-Risk or Churned customers to bring them back.