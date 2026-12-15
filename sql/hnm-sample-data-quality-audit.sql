-- ============================================================================
-- STEP 1: DATA QUALITY AUDIT (RAW TABLES IN public SCHEMA)
-- ============================================================================

-- 1. ROW COUNTS & PRIMARY KEY UNIQUENESS
SELECT
	'hm_customers_sample' AS table_name,
	COUNT(*) AS total_rows,
	COUNT(DISTINCT customer_id) AS unique_keys,
	COUNT(*) - COUNT(DISTINCT customer_id) AS duplicate_keys
FROM 
	public.hm_customers_sample
UNION ALL
SELECT 
	'hm_articles_sample' AS table_name,
	COUNT(*) AS total_rows,
	COUNT(DISTINCT article_id) AS unique_keys,
	COUNT(*) - COUNT(DISTINCT article_id) AS duplicate_keys
FROM 
	public.hm_articles_sample
UNION ALL
SELECT 
	'hm_transactions_sample' AS table_name,
	COUNT(*) AS total_rows,
	NULL AS unique_keys,
	NULL AS duplicate_keys
FROM 
	public.hm_transactions_sample;


-- 2. EXACT DUPLICATE CHECK IN TRANSACTIONS
-- Note: In H&M data, identical rows often mean a customer bought multiple
-- units of the same item on the same day (not necessarily a data error).
WITH 
duplicate_tx AS (
	SELECT 
		t_dat,
		customer_id,
		article_id,
		price,
		sales_channel_id,
		COUNT(*) AS row_occurrences
	FROM 
		public.hm_transactions_sample
	GROUP BY 
		t_dat, 
		customer_id, 
		article_id, 
		price, 
		sales_channel_id
	HAVING 
		COUNT(*) > 1
)
SELECT 
	COUNT(*) AS repeated_combinations,
	COALESCE(SUM(row_occurrences - 1), 0) AS extra_rows,
	MAX(row_occurrences) AS max_units_same_item_day
FROM 
	duplicate_tx;


-- 3. MISSING VALUES (NULLs & BLANK STRINGS)
-- 3a. Customers
SELECT 
	COUNT(*) AS total_customers,
	COUNT(*) FILTER (WHERE fn IS NULL) AS null_fn,
	COUNT(*) FILTER (WHERE active IS NULL) AS null_active,
	COUNT(*) FILTER (WHERE club_member_status IS NULL OR TRIM(club_member_status) = '') AS missing_club_status,
	COUNT(*) FILTER (WHERE fashion_news_frequency IS NULL OR TRIM(fashion_news_frequency) = '') AS missing_news_freq,
	COUNT(*) FILTER (WHERE age IS NULL) AS null_age,
	ROUND(100.0 * COUNT(*) FILTER (WHERE age IS NULL) / NULLIF(COUNT(*), 0), 2) AS pct_null_age,
	COUNT(*) FILTER (WHERE postal_code IS NULL OR TRIM(postal_code) = '') AS missing_postal_code
FROM 
	public.hm_customers_sample;

-- 3b. Transactions
SELECT 
	COUNT(*) AS total_transactions,
	COUNT(*) FILTER (WHERE t_dat IS NULL) AS null_date,
	COUNT(*) FILTER (WHERE customer_id IS NULL OR TRIM(customer_id) = '') AS missing_customer_id,
	COUNT(*) FILTER (WHERE article_id IS NULL) AS null_article_id,
	COUNT(*) FILTER (WHERE price IS NULL) AS null_price,
	COUNT(*) FILTER (WHERE sales_channel_id IS NULL) AS null_channel
FROM 
	public.hm_transactions_sample;

-- 3c. Articles (core text fields)
SELECT 
	COUNT(*) AS total_articles,
	COUNT(*) FILTER (WHERE prod_name IS NULL OR TRIM(prod_name) = '') AS missing_prod_name,
	COUNT(*) FILTER (WHERE detail_desc IS NULL OR TRIM(detail_desc) = '') AS missing_detail_desc
FROM 
	public.hm_articles_sample;


-- 4. OUTLIERS & NUMERIC / DATE RANGE VALIDATION
-- 4a. Customer age distribution
SELECT 
	MIN(age) AS min_age,
	PERCENTILE_CONT(0.01) WITHIN GROUP (ORDER BY age) AS p01_age,
	PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY age) AS median_age,
	PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY age) AS p99_age,
	MAX(age) AS max_age,
	COUNT(*) FILTER (WHERE age < 13 OR age > 100) AS suspicious_age_count
FROM 
	public.hm_customers_sample;

-- 4b. Transaction dates & price distribution (raw and estimated USD)
SELECT 
	MIN(t_dat) AS min_date,
	MAX(t_dat) AS max_date,
	COUNT(*) FILTER (WHERE price <= 0) AS non_positive_prices,
	ROUND((MIN(price) * 590)::NUMERIC, 2) AS min_est_usd,
	ROUND((PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY price) * 590)::NUMERIC, 2) AS median_est_usd,
	ROUND((PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY price) * 590)::NUMERIC, 2) AS p99_est_usd,
	ROUND((MAX(price) * 590)::NUMERIC, 2) AS max_est_usd
FROM 
	public.hm_transactions_sample;


-- 5. CATEGORICAL & LOGICAL COLUMN VALIDATION
-- 5a. Club member status & newsletter frequency values (spot casing/typos)
SELECT 
	club_member_status,
	fashion_news_frequency,
	COUNT(*) AS customer_count
FROM 
	public.hm_customers_sample
GROUP BY 
	club_member_status, 
	fashion_news_frequency
ORDER BY 
	customer_count DESC;

-- 5b. Logical check: FN vs Active flags (can someone be Active without FN?)
SELECT 
	fn,
	active,
	COUNT(*) AS customer_count
FROM 
	public.hm_customers_sample
GROUP BY 
	fn, 
	active
ORDER BY 
	customer_count DESC;

-- 5c. Sales channel domain check (should only be 1 = In-Store, 2 = Online)
SELECT 
	sales_channel_id,
	COUNT(*) AS tx_count,
	ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_total
FROM 
	public.hm_transactions_sample
GROUP BY 
	sales_channel_id
ORDER BY 
	sales_channel_id;


-- 6. REFERENTIAL INTEGRITY (ORPHAN KEY CHECK)
WITH 
orphan_check AS (
	SELECT 
		COUNT(*) FILTER (WHERE c.customer_id IS NULL) AS orphan_customers,
		COUNT(*) FILTER (WHERE a.article_id IS NULL) AS orphan_articles
	FROM 
		public.hm_transactions_sample AS t
	LEFT JOIN 
		public.hm_customers_sample AS c
		ON t.customer_id = c.customer_id
	LEFT JOIN 
		public.hm_articles_sample AS a
		ON t.article_id = a.article_id
)
SELECT 
	orphan_customers,
	orphan_articles
FROM orphan_check;