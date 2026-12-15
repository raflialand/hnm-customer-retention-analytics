-- ============================================================================
-- STEP 4: BUILD mart LAYER (RFM, COHORT RETENTION, CHANNEL & CATEGORY SUMMARY)
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS mart;

DROP TABLE IF EXISTS mart.mart_customer_rfm;
DROP TABLE IF EXISTS mart.mart_monthly_retention;
DROP TABLE IF EXISTS mart.mart_monthly_channel_category;

-- 1. MART_CUSTOMER_RFM (1 baris per pelanggan = 68.599 baris)
CREATE TABLE mart.mart_customer_rfm AS
WITH 
snapshot AS (
	SELECT 
		MAX(transaction_date) AS snapshot_date
	FROM 
		dwh.fact_sales
),
visit_days AS (
	SELECT DISTINCT 
		customer_id, 
		transaction_date
	FROM 
		dwh.fact_sales
),
visit_gaps AS (
	SELECT
		customer_id,
		transaction_date - LAG(transaction_date) OVER (
			PARTITION BY customer_id ORDER BY transaction_date
		) AS days_since_prev_visit
	FROM 
		visit_days
),
customer_cadence AS (
	SELECT
		customer_id,
		ROUND(AVG(days_since_prev_visit)::NUMERIC, 1) AS avg_days_between_visits,
		ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY days_since_prev_visit)::NUMERIC, 1) AS median_days_between_visits
	FROM 
		visit_gaps
	WHERE 
		days_since_prev_visit IS NOT NULL
	GROUP BY 
		customer_id
),
customer_agg AS (
	SELECT	
		customer_id,
		MIN(transaction_date) AS first_purchase_date,
		MAX(transaction_date) AS last_purchase_date,
		DATE_TRUNC('month', MIN(f.transaction_date))::DATE AS cohort_month,
		(MAX(s.snapshot_date) - MAX(f.transaction_date))::INT AS recency_days,
		COUNT(DISTINCT f.basket_id)::INT AS frequency,
		COUNT(*)::INT AS total_items,
		SUM(f.est_price_usd)::NUMERIC(12, 2) AS monetary_usd,
		ROUND(SUM(f.est_price_usd) / NULLIF(COUNT(DISTINCT f.basket_id), 0), 2)::NUMERIC(10, 2) AS aov_usd,
		ROUND(AVG(f.est_price_usd), 2)::NUMERIC(5, 2) AS avg_discount_pct,
		(COUNT(DISTINCT basket_id) >= 2) AS is_repeat_customer,
		CASE
			WHEN COUNT(DISTINCT f.sales_channel_id) = 2 THEN 'Omnichannel'
			WHEN MAX(f.sales_channel_id) = 1 THEN 'In-Store Only'
			ELSE 'Online Only'
		END AS channel_segment 
	FROM 
		dwh.fact_sales AS f
	CROSS JOIN 
		snapshot AS s
	GROUP BY 
		customer_id
),
rfm_scored AS (
	SELECT 
		*,
		NTILE(5) OVER(ORDER BY recency_days DESC) 				AS r_score,
		NTILE(5) OVER(ORDER BY frequency ASC, monetary_usd ASC) AS f_score,
		NTILE(5) OVER(ORDER BY monetary_usd ASC) 				AS m_score
	FROM
		customer_agg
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
		WHEN r.r_score >= 3 AND r.f_score >= 4					  THEN 'Loyal Customers'
		WHEN r.r_score >= 4 AND r.frequency = 1					  THEN 'New Customers'
		WHEN r.r_score >= 4 AND r.f_score IN (2, 3)				  THEN 'Potential Loyalists'
		WHEN r.r_score <= 2 AND r.f_score >= 3					  THEN 'At-Risk'
		WHEN r.r_score = 3  AND r.f_score <= 3					  THEN 'Need Attention'
		ELSE 'Hibernating / Lost'
	END AS rfm_segment
FROM 
	rfm_scored AS r
JOIN 
	dwh.dim_customers AS c
	ON r.customer_id = c.customer_id
LEFT JOIN 
	customer_cadence AS cad
	ON r.customer_id = cad.customer_id;

ALTER TABLE mart.mart_customer_rfm
	ADD CONSTRAINT pk_mart_customer_rfm PRIMARY KEY (customer_id);


-- 2. MART_MONTHLY_RETENTION (Cohort Month x Bulan Ke-N)
CREATE TABLE mart.mart_monthly_retention AS
WITH 
customer_cohorts AS (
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
	FROM 
		customer_cohorts AS cc
	JOIN 
		cohort_activity AS ca
		ON cc.customer_id = ca.customer_id
	GROUP BY 
    	cc.cohort_month, month_number
),
cohort_sizes AS (
	SELECT
		cohort_month,
		retained_customers AS cohort_size
	FROM 
		cohort_index
	WHERE 
		month_number = 0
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
FROM 
	cohort_index AS ci
JOIN 
	cohort_sizes AS cs
	ON ci.cohort_month = cs.cohort_month
ORDER BY 
	ci.cohort_month, 
	ci.month_number;

ALTER TABLE mart.mart_monthly_retention
	ADD CONSTRAINT pk_mart_monthly_retention PRIMARY KEY (cohort_month, month_number);


-- 3. MART_MONTHLY_CHANNEL_CATEGORY (Bulanan x Channel x Kategori Produk)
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
FROM 
	dwh.fact_sales AS f
JOIN 
	dwh.dim_date AS d
	ON f.date_key = d.date_key
JOIN 
	dwh.dim_sales_channel AS sc
	ON f.sales_channel_id = sc.sales_channel_id
JOIN 
	dwh.dim_articles AS a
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


-- 4. VERIFIKASI JUMLAH BARIS & PREVIEW SEGMEN RFM
SELECT 
	'mart_customer_rfm' AS table_name, 
	COUNT(*) AS row_count 
FROM
	mart.mart_customer_rfm
UNION ALL
SELECT 
	'mart_monthly_retention', 
	COUNT(*) 
FROM 
	mart.mart_monthly_retention
UNION ALL
SELECT 
	'mart_monthly_channel_category', 
	COUNT(*) 
FROM 
	mart.mart_monthly_channel_category;

SELECT
	rfm_segment,
	COUNT(*) AS customer_count,
	ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_customers,
	SUM(monetary_usd) AS total_revenue_usd,
	ROUND(100.0 * SUM(monetary_usd) / SUM(SUM(monetary_usd)) OVER (), 2) AS pct_revenue,
	ROUND(AVG(monetary_usd), 2) AS avg_clv_usd
FROM 
	mart.mart_customer_rfm
GROUP BY 
	rfm_segment
ORDER BY 
	total_revenue_usd DESC;