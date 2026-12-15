# H&M Customer Behavior & Retention Analytics (2018-2020)






An end-to-end retail analytics case study analyzing a **5% customer-sampled subset** (`68,599` registered shoppers, `1,568,256` item transactions, `76,863` SKUs) of Kaggle's **H&M Personalized Fashion Recommendations** dataset (`2018-09-20` to `2020-09-22`). Built with a 4-layer PostgreSQL pipeline (`public` -> `stg` -> `dwh` -> `mart`) and a 4-page interactive Power BI dashboard.

---

## Executive Summary (PASR)

| Dimension | Summary |
| :--- | :--- |
| **Problem** | Rising acquisition costs and 2020 COVID-19 store closures accelerated a shift to e-commerce, leaving blind spots around churn timing, CRM ROI, and omnichannel value. |
| **Approach** | Ran a 6-part SQL data quality audit, engineered `basket_id` and USD price scaling (`* 590`), and modeled a 5-table `dwh` Star Schema plus 3 standalone `mart` tables in PostgreSQL. |
| **Solution** | Delivered a 4-page Power BI dashboard (`11` DAX measures) covering Executive Overview, RFM & Demographics, Retention & CRM Impact, and Omnichannel & Merchandising. |
| **Result (Findings)** | `35.16%` of active shoppers (`Champions` + `Loyal`) drive `79.22%` (`$20.38M`) of `$25.73M` revenue; `Omnichannel` buyers deliver `3.3x` higher CLV than `Online Only`; `Regularly` newsletter subscribers show `+39.7%` higher CLV than non-subscribers. |

---

## Architecture & Data Model

This project follows **CRISP-DM** across a 4-layer PostgreSQL architecture:

```text
public (Raw 5% Sample)  ->  stg (Cleaned & Typed)  ->  dwh (5-Table Star Schema)  ->  mart (3 Standalone Marts)  ->  Power BI (4 Pages)
```

### Entity-Relationship Diagram (ERD)

#### 1. DBeaver Star Schema ERD (`dwh`)


#### 2. Logical Schema Diagram (`dwh` Star Schema & Standalone `mart` Layer)

```mermaid
erDiagram
    dim_customers ||--o{ fact_sales : "customer_id"
    dim_articles ||--o{ fact_sales : "article_id"
    dim_date ||--o{ fact_sales : "date_key"
    dim_sales_channel ||--o{ fact_sales : "sales_channel_id"

    fact_sales {
        bigint transaction_id PK
        bigint basket_id
        int date_key FK
        date transaction_date
        varchar customer_id FK
        int article_id FK
        int sales_channel_id FK
        numeric raw_price
        numeric est_price_usd
        numeric article_max_price_usd
        numeric est_discount_pct
    }

    dim_customers {
        varchar customer_id PK
        boolean is_fn_subscribed
        boolean is_active_communicator
        varchar club_member_status
        varchar fashion_news_frequency
        int age
        varchar age_group
        int age_group_sort
        varchar postal_code
    }

    dim_articles {
        int article_id PK
        int product_code
        varchar prod_name
        varchar product_type_name
        varchar product_group_name
        varchar graphical_appearance_name
        varchar colour_group_name
        varchar perceived_colour_master_name
        varchar department_name
        varchar index_name
        varchar index_group_name
        varchar section_name
        varchar garment_group_name
        text detail_desc
    }

    dim_date {
        int date_key PK
        date full_date
        int year
        int quarter
        varchar year_quarter
        int month
        varchar month_name
        varchar year_month
        int day_of_week
        varchar day_name
        boolean is_weekend
        varchar season
        varchar covid_period
    }

    dim_sales_channel {
        int sales_channel_id PK
        varchar channel_name
    }

    mart_customer_rfm {
        varchar customer_id PK
        int recency_days
        int frequency
        numeric monetary_usd
        varchar rfm_segment
        varchar channel_segment
        numeric median_days_between_visits
    }

    mart_monthly_retention {
        date cohort_month PK
        int month_number PK
        int cohort_size
        int retained_customers
        numeric retention_rate_pct
    }

    mart_monthly_channel_category {
        varchar year_month
        varchar covid_period
        varchar channel_name
        varchar index_group_name
        varchar product_group_name
        int total_baskets
        numeric total_revenue_usd
        numeric avg_discount_pct
    }
```

### Layer Breakdown
- **`dwh.fact_sales`** (`1,568,256` rows): Item-level transactions (`869.61K` synthetic baskets) with surrogate `transaction_id`, `basket_id`, `est_price_usd`, and inferred `est_discount_pct`.
- **`dwh.dim_customers`** (`68,599` rows): Standardized CRM flags (`is_fn_subscribed`, `is_active_communicator`), `club_member_status`, `fashion_news_frequency`, `age_group`, and `age_group_sort`.
- **`dwh.dim_articles`** (`76,863` rows): Pruned from `25` to `14` BI-ready product hierarchy, visual, and description columns.
- **`dwh.dim_date`** (`734` continuous days): Gap-free calendar (`2018-09-20` to `2020-09-22`) with `season` and `covid_period` (`Pre-COVID` vs. `COVID-19`).
- **`dwh.dim_sales_channel`** (`2` rows): `1` (`In-Store`) and `2` (`Online`).
- **Standalone `mart` Tables:** `mart.mart_customer_rfm` (`68,154` active buyers; `445` / `0.65%` zero-purchase accounts excluded), `mart.mart_monthly_retention` (`325` cohort-month rows), and `mart.mart_monthly_channel_category` (`2,215` rows). Kept intentionally without inter-mart Foreign Keys to prevent Many-to-Many fan-out double-counting in Power BI.

---

## Key Analytical Findings

### 1. Executive Overview & COVID-19 Channel Shift
- **Scale & Repeat Base:** `$25.73M` Total Est. Revenue across `68.15K` active shoppers (`$377.53` avg CLV, `66.75%` repeat purchase rate).
- **2020 Lockdown Shock:** Online drives `75.23%` (`$19.36M`) vs. In-Store `24.77%` (`$6.37M`). In April 2020, In-Store dropped to `$0` while Online peaked at `$1.08M`.

### 2. Customer Segmentation (RFM & Demographics)
- **Pareto Concentration:** `Champions` (`24.74%`, `$1,013.05` avg CLV) and `Loyal Customers` (`10.42%`, `$465.16` avg CLV) generate **`79.22%` (`$20.38M`)** of revenue.
- **Win-Back Priority:** `At-Risk` (`9,312` shoppers / `13.66%`, `$2.52M` spend, `$270.44` avg CLV) is the prime win-back target, whereas `Hibernating / Lost` (`17,950` / `26.34%` headcount) contributes only `3.86%` (`$55.33` avg CLV).
- **Demographics:** Overall Median CLV is `$143.92` (`6.69` avg baskets); ages **`25-34`** lead both total revenue (`~$9.3M`) and median CLV (`~$200`).

### 3. Retention & CRM Impact
- **Repurchase Cadence:** Repeat buyers take a median of **`42` days** between visits.
- **Cohort Drop-Off:** Month 1 retention declined from `43.11%` (`2018-09`) to `10.91%-19.57%` (`2019-06` onward, `9.07%` in `2020-08`), with a synchronized June 2020 seasonal rebound (`15.01%-17.04%`).
- **CRM Lift:** `Regularly` Fashion News subscribers reach **`$463.81` avg CLV** and **`74.68%` repeat rate**, vs. `$332.01` and `62.56%` for non-subscribers (**`+39.7%`** CLV lift). `Monthly` subscribers (`74.19%` repeat rate) show lower avg CLV (`$251.35`).

### 4. Omnichannel & Merchandising
- **3.3x Omnichannel Multiplier:** `Omnichannel` buyers generate **`$719.95` avg CLV** (`13.2` baskets), which is **`3.3x`** higher than `Online Only` (`$218.68`, `3.1` baskets) and **`6.0x`** higher than `In-Store Only` (`$120.14`, `3.2` baskets).
- **Category Anchors:** Across `869.61K` baskets (`13.16%` avg inferred markdown), revenue is led by `Garment Upper body` (`$9.9M`), `Garment Lower body` (`$6.7M`), and `Garment Full body` (`$3.8M`).

---

## Recommendations

| Priority | Initiative | Target Segment | Recommendation |
| :---: | :--- | :--- | :--- |
| **1** | **Pre-Day 42 `At-Risk` Win-Back** | `9,312` `At-Risk` shoppers (`$2.52M` spend, `$270.44` avg CLV); deprioritize `Hibernating / Lost` (`$55.33` CLV). | Trigger automated win-back offers ahead of the `42`-day median repeat window and shift budget away from `Hibernating / Lost`. |
| **2** | **Fashion News Opt-In Push** | Non-subscribed `ACTIVE` Club Members (`$332.01` CLV, `62.56%` repeat) vs. `Regularly` (`$463.81` CLV, `74.68%` repeat). | Prompt `Regularly` newsletter sign-ups at checkout and POS, paired with Month 1 onboarding nudges. |
| **3** | **Store-to-App Omnichannel Nudges** | Single-channel buyers (`In-Store Only` `$120.14`; `Online Only` `$218.68`) vs. `Omnichannel` (`$719.95` CLV). | Offer app-exclusive perks, digital receipts, and bundles anchored on `Garment Upper`, `Lower`, and `Full body` at `13.16%` avg markdown. |

*Validation Note: All three initiatives should be rolled out via controlled A/B tests (holdout vs. treatment groups) to measure incremental retention and CLV lift.*

---

## Repository Structure & Documentation

```text
.
├── docs/
│   ├── 00_business_problem_and_kpi_map.md
│   ├── 01_data_quality_audit.md
│   ├── 02_staging_data_cleaning.md
│   ├── 03_dwh_star_schema.md
│   ├── 04_mart_analytics_layer.md
│   ├── 05_insights_and_recommendations.md
│   ├── h_m_retail_analytics_project_summary.md
│   └── postgres - hnm_sample - dwh.png
├── ipynb/                                       # Exploratory / sampling notebooks
├── power_bi/
│   ├── assets/                                  # Dashboard logos & background images
│   ├── hnm_sample_data_visualization.pbix       # Interactive Power BI report (11 DAX measures)
│   └── hnm_sample_data_visualization.pdf        # Exported 4-page dashboard PDF
├── sql/
│   ├── hnm-sample-data-quality-audit.sql
│   ├── hnm-sample-data-staging.sql
│   ├── hnm-sample-data-preparation.sql
│   ├── hnm-sample-load-dwh.sql
│   └── hnm-sample-data-mart.sql
├── .gitignore                                   # Excludes raw dataset/ and *.csv files
└── README.md
```

### Step-by-Step Documentation
1. [Step 0: Business Problem \& KPI Map](https://www.google.com/search?q=docs%2F00_business_problem_and_kpi_map.md)
2. [Step 1: Data Quality Audit](https://www.google.com/search?q=docs%2F01_data_quality_audit.md)
3. [Step 2: Staging \& Data Cleaning (stg)](https://www.google.com/search?q=docs%2F02_staging_data_cleaning.md)
4. [Step 3: Data Warehouse Star Schema (dwh)](https://www.google.com/search?q=docs%2F03_dwh_star_schema.md)
5. [Step 4: Analytics Mart Layer (mart)](https://www.google.com/search?q=docs%2F04_mart_analytics_layer.md)
6. [Step 5: Insights, Recommendations \& Deployment](https://www.google.com/search?q=docs%2F05_insights_and_recommendations.md)

---

## Dataset Source & Citation
Raw CSV files are excluded from this repository via `.gitignore`. The original dataset is available on [Kaggle: H&M Personalized Fashion Recommendations](https://www.kaggle.com/competitions/h-and-m-personalized-fashion-recommendations).

> Carlos García Ling, ElizabethHMGroup, FridaRim, inversion, Jaime Ferrando, Maggie, neuraloverflow, and xlsrln. *H&M Personalized Fashion Recommendations*. Kaggle, 2022.
