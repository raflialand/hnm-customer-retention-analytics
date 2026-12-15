# H&M Retail Analytics — Step 0: Business Problem & KPI Map

**Project:** H&M Customer Behavior & Retention Analytics (2018–2020)  
**Dataset:** 5% Customer-Sampled H&M Personalized Fashion Recommendations (`68,599` customers | `1,568,256` item transactions | `76,863` articles)  
**Time Window:** `2018-09-20` to `2020-09-22` (24 months covering Pre-COVID and COVID-19 periods)

---

## 1. Business Context & Target Stakeholders

H&M operates a high-volume, fast-fashion **omnichannel retail model** spanning physical stores (`In-Store`) and e-commerce (`Online`). In fast fashion, sustainable growth depends less on one-time transactions and more on **repeat purchase frequency**, **loyalty/CRM engagement**, **seasonal merchandising**, and **converting single-channel shoppers into higher-value omnichannel buyers**.

### Who Uses This Analysis
| Stakeholder | Primary Decision They Need to Make |
| :--- | :--- |
| **Head of CRM & Retention Marketing** | Which customer segments to prioritize for VIP rewards vs. win-back promotions, and whether newsletter/club programs actually lift spend |
| **Omnichannel / E-Commerce Lead** | How to retain the 2020 COVID-19 wave of online buyers and convert store-only shoppers into omnichannel customers |
| **Merchandising Manager** | Which product categories drive repeat visits and where revenue relies heavily on markdowns |

---

## 2. Core Business Problem & Analytical Objective

**Business Problem:**  
Acquiring new fashion shoppers is costly, and 2020 COVID-19 disruptions accelerated a shift from physical stores to online shopping. Without visibility into *who* drives repeat revenue, *when* new customers typically churn, and *which* channels, CRM touchpoints, or product categories create loyal shoppers, marketing and merchandising budgets risk being spent on low-impact promotions.

**Main Analytical Objective:**  
> *"Increase Customer Retention and Revenue by Identifying High-Value Segments, Drivers of Repeat Purchases, and Omnichannel Buying Behavior (2018–2020)."*

---

## 3. Business Questions → KPI & Decision Map

| # | Business Question | Core KPIs | Exact Formula / Logic (`dwh` Layer) | Actionable Business Decision |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **RFM & Demographics:** Who are our Champions/Loyal vs. At-Risk customers, and which age groups drive revenue? | • Total Est. Revenue (USD)<br>• Customer Lifetime Value (CLV)<br>• RFM Segment Share<br>• Revenue & AOV by `age_group` | • `SUM(est_price_usd)`<br>• `SUM(est_price_usd) / COUNT(DISTINCT customer_id)`<br>• **R:** `DATE '2020-09-22' - MAX(transaction_date)`<br>• **F:** `COUNT(DISTINCT basket_id)`<br>• **M:** `SUM(est_price_usd)` | Protect **Champions** with early collection access; launch targeted win-back offers for high-M **At-Risk** shoppers; focus ad spend on top-performing age brackets. |
| **2** | **Cohort Retention & Cadence:** When do new customers typically drop off, and how many days pass between repeat purchases? | • Repeat Purchase Rate<br>• Monthly Cohort Retention %<br>• Median Days Between Purchases | • `% customers with COUNT(DISTINCT basket_id) >= 2`<br>• `% of Cohort Month 0 buyers active in Month +1, +2, ...`<br>• Median `LEAD(transaction_date) - transaction_date` per customer basket | Trigger automated retention emails or vouchers *just before* the sharpest drop-off window (e.g., ahead of the median repeat-purchase interval). |
| **3** | **CRM Effectiveness:** Do active Club Members and Fashion News subscribers spend more or buy more frequently? | • CLV by CRM Tier<br>• Avg Baskets per Customer<br>• Average Order Value (AOV)<br>• Repeat Rate by `club_member_status`, `is_fn_subscribed`, `fashion_news_frequency` | • `AOV = SUM(est_price_usd) / COUNT(DISTINCT basket_id)`<br>• Compare `Regularly` vs. `Monthly` vs. `None` and `ACTIVE` vs. `PRE-CREATE` / `LEFT CLUB` | Quantify CRM revenue lift to justify expanding Club & newsletter sign-ups—or redesign underperforming email cadences. |
| **4** | **Omnichannel & Merchandising:** How did COVID-19 shift buying from In-Store to Online, do omnichannel buyers have higher CLV, and which categories drive repeat visits? | • Online vs. In-Store Revenue Share (`Pre-COVID` vs. `COVID-19`)<br>• Omnichannel vs. Single-Channel CLV & Frequency<br>• Top Categories by Revenue, Repeat Rate & Est. Markdown % | • Group by `dim_date.covid_period` & `dim_sales_channel.channel_name`<br>• Classify buyers: `In-Store Only`, `Online Only`, `Omnichannel`<br>• `AVG(est_discount_pct)` by `index_group_name` / `product_group_name` | Incentivize single-channel store shoppers to try the app/web; feature high-repeat "gateway" categories in onboarding campaigns; curb excessive discounting. |

---

## 4. Scope Boundaries & Data Limitations

Documenting what the dataset **cannot** measure prevents misleading KPIs:

- **No Profit or COGS:** Revenue is top-line sales only (`est_price_usd`); gross margin and net profit cannot be calculated.
- **Estimated USD Prices:** Raw prices were scaled by H&M; multiplying by `590` gives realistic USD estimates (`$14.99` median, `$299.00` max), while all relative comparisons (%, rankings, RFM scores) remain exact.
- **No Returns or Cancellations:** Multi-size online orders ("bracketing") appear as separate item rows; actual net revenue after returns is not observable.
- **Synthetic Order / Basket ID:** Because no raw `order_id` exists, one shopping trip (`basket_id`) is defined as a unique `(customer_id, transaction_date, sales_channel_id)` combination.
- **No Geographic Mapping:** `postal_code` is a 64-character privacy hash, so regional/store-level maps are out of scope.
- **5% Customer Sample:** All absolute totals represent a 5% customer cohort (`68,599` shoppers with 100% of their 2-year history), so rates, averages, shares, and behavioral patterns are the primary focus rather than company-wide dollar totals.

---

## 5. Planned Dashboard Blueprint (4 Pages)

1. **Executive Overview:** Headline KPIs (Est. Revenue, Baskets, Customers, AOV, Repeat Rate), monthly revenue trend (`Pre-COVID` vs. `COVID-19`), and In-Store vs. Online share.
2. **Customer Segmentation (RFM & Demographics):** RFM segment distribution, Champions vs. At-Risk revenue contribution, and revenue/AOV across `age_group` (using medians alongside means for right-skewed spend).
3. **Retention & CRM Impact:** Monthly cohort retention heatmap, median days between purchases, and CLV/frequency lift across Club status and Fashion News frequency.
4. **Omnichannel & Merchandising:** Omnichannel vs. Single-Channel CLV comparison, 2020 channel shift, top-performing product hierarchies, and inferred markdown sensitivity (`est_discount_pct`).
