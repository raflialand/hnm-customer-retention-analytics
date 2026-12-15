# H&M Retail Analytics: Step 5 - Insights, Recommendations & Deployment (`Evaluation & Deployment`)

**CRISP-DM Phases:** Phase 5 (Evaluation) & Phase 6 (Deployment)  
**Data Sources:** PostgreSQL `dwh` & `mart` schemas (`68,154` active shoppers | `1,568,256` transactions | `2018-09-20` to `2020-09-22`)  
**BI Deliverable:** 4-Page Interactive Power BI Dashboard (`11` DAX measures in `_measures`, Power Query `fn_frequency_sort`)

---

## 1. Executive Summary (PASR Snapshot)

| Dimension | Summary |
| :--- | :--- |
| **Problem** | High acquisition costs and 2020 COVID-19 store closures accelerated an online shift, leaving blind spots around churn timing, CRM ROI, and omnichannel value. |
| **Approach** | Audited and modeled `1.57M` transactions across `68.6K` shoppers and `76.9K` SKUs in PostgreSQL using a 4-layer Medallion pipeline (`public` -> `stg` -> `dwh` Star Schema -> `mart`). |
| **Solution** | Built a 4-page Power BI dashboard (`Executive Overview`, `RFM & Demographics`, `Retention & CRM Impact`, `Omnichannel & Merchandising`) and defined targeted CRM, win-back, and omnichannel actions. |
| **Result (Findings)** | `35.16%` of shoppers (`Champions` + `Loyal`) generate `79.22%` (`$20.38M`) of `$25.73M` revenue; `Omnichannel` buyers deliver `3.3x` higher CLV than `Online Only`; `Regularly` newsletter subscribers show `+39.7%` higher CLV than non-subscribers. |

---

## 2. Evaluation: Findings Mapped to the 4 Business Questions

### BQ1: RFM Segmentation & Demographics (Power BI Page 2)
- **Pareto Revenue Concentration:** `Champions` (`16,861` shoppers / `24.74%`, `$1,013.05` avg CLV) and `Loyal Customers` (`7,102` / `10.42%`, `$465.16` avg CLV) make up **`35.16%`** of active shoppers yet generate **`79.22%` (`$20.38M`)** of total estimated revenue (`$25.73M`).
- **High-Value Churn Pool vs. Low-ROI Spend:** `At-Risk` shoppers (`9,312` / `13.66%`, `$2.52M` historical spend, `$270.44` avg CLV) represent the highest-ROI win-back pool. By contrast, `Hibernating / Lost` is the largest headcount segment (`17,950` / `26.34%`) but contributes only **`3.86%`** (`$993.20K`) of revenue at `$55.33` avg CLV.
- **Demographic Core:** Overall Median CLV is **`$143.92`** (`6.69` avg baskets). The **`25-34`** age bracket leads both total revenue (`~$9.3M`) and median CLV (`~$200`), ahead of `18-24` and `45-54` (`~$5.0M` each).

### BQ2: Cohort Retention & Purchase Cadence (Power BI Page 3)
- **Repurchase Cadence:** Repeat shoppers (`66.75%` of active buyers) take a median of **`42` days** between visits, establishing an actionable pre-churn trigger window.
- **Month 1 Retention Drop:** Early `2018-09` cohorts retained **`43.11%`** in Month 1, whereas cohorts from `2019-06` onward dropped to **`10.91%-19.57%`** (`9.07%` in `2020-08`).
- **Seasonal Rebound:** Multiple cohorts show a synchronized **June 2020** activity bump (`2019-06` M12 = `17.04%`, `2019-07` M11 = `15.44%`, `2019-08` M10 = `15.01%`), reflecting post-lockdown seasonal demand.

### BQ3: CRM & Fashion News Effectiveness (Power BI Page 3)
- **Newsletter Revenue & Repeat Lift:** Customers receiving Fashion News **`Regularly`** achieve **`$463.81` avg CLV** and a **`74.68%` repeat rate**, outperforming non-subscribers (`None`: `$332.01` avg CLV, `62.56%` repeat rate) by **`+39.7%` CLV**.
- **Monthly Cadence Nuance:** `Monthly` subscribers (`31` customers in sample) show a high repeat rate (`74.19%`) but lower avg CLV (`$251.35`), suggesting `Regularly` is the strongest driver of both frequency and spend.

### BQ4: COVID-19 Channel Shift, Omnichannel Value & Merchandising (Power BI Pages 1 & 4)
- **2020 Channel Shock:** Online drives **`75.23%` (`$19.36M`)** of 2-year revenue vs. **`24.77%` (`$6.37M`)** In-Store. During April 2020 lockdowns, In-Store revenue dropped to **`$0`** while Online surged to a **`$1.08M`** monthly peak.
- **3.3x Omnichannel Multiplier:** **`Omnichannel`** shoppers generate **`$719.95` avg CLV** (`13.2` baskets), which is **`3.3x`** higher than `Online Only` (`$218.68`, `3.1` baskets) and **`6.0x`** higher than `In-Store Only` (`$120.14`, `3.2` baskets).
- **Category Anchors & Markdowns:** Across **`869.61K` baskets**, revenue is anchored by `Garment Upper body` (`$9.9M`), `Garment Lower body` (`$6.7M`), and `Garment Full body` (`$3.8M`) at a controlled **`13.16%`** average inferred markdown.

---

## 3. Target & Actionable Recommendations

| Priority | Initiative | Target Segment & Verified Baseline | Concrete Recommendation |
| :---: | :--- | :--- | :--- |
| **1** | **Pre-Day 42 `At-Risk` Win-Back** | `9,312` `At-Risk` shoppers (`13.66%` of base, `$2.52M` spend, `$270.44` avg CLV); deprioritize `Hibernating / Lost` (`$55.33` CLV). | Trigger automated win-back offers ahead of the **`42`-day** median repeat-visit window, and shift paid retention budget away from `Hibernating / Lost`. |
| **2** | **Fashion News Opt-In Push** | Non-subscribed `ACTIVE` Club Members (`None`: `$332.01` CLV, `62.56%` repeat) vs. `Regularly` (`$463.81` CLV, `74.68%` repeat). | Prompt **`Regularly`** Fashion News sign-ups at online checkout and in-store POS, paired with Month 1 onboarding nudges to address the `10.91%-19.57%` early retention drop-off. |
| **3** | **Store-to-App Omnichannel Nudges** | Single-channel buyers (`In-Store Only`: `$120.14` CLV; `Online Only`: `$218.68` CLV) vs. `Omnichannel` (`$719.95` CLV, `13.2` baskets). | Offer app-exclusive perks, digital store receipts, and cross-channel bundles anchored on `Garment Upper body` (`$9.9M`), `Lower body` (`$6.7M`), and `Full body` (`$3.8M`) at `13.16%` avg markdown. |

**Validation Note:** Because historical observational data cannot isolate causal lift on its own, all three initiatives should be rolled out via **controlled A/B tests** (holdout vs. treatment groups) to measure incremental retention and CLV lift before full-scale deployment.

---

## 4. Deployment Summary (BI & Repository Deliverables)

- **PostgreSQL Pipeline:** Reproducible SQL scripts (`00` to `04`) covering audit (`public`), cleaning (`stg`), 5-table Star Schema (`dwh`), and 3 standalone analytics marts (`mart`).
- **Power BI Report (4 Interactive Pages):**
  1. `Executive Overview` (KPI cards, monthly channel trend, channel share donut)
  2. `RFM & Demographics` (RFM revenue bars, age group revenue & median CLV combo chart)
  3. `Retention & CRM Impact` (25-month cohort retention heatmap, Fashion News CLV & repeat rate combo chart)
  4. `Omnichannel & Merchandising` (Channel segment CLV & baskets combo chart, top 10 product categories)
- **Portfolio Presentation:** 13-slide CRISP-DM case study (`Slides 6 to 18`) paired with a 1-row PASR executive summary.
