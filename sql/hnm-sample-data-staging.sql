-- ============================================================================
-- STEP 2: CREATE stg SCHEMA & CLEANED TABLES
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS stg;

-- 1. CLEANED CUSTOMERS
DROP TABLE IF EXISTS stg.stg_customers;

CREATE TABLE stg.stg_customers AS
WITH 
cleaned_customers AS (
	SELECT
		TRIM(customer_id) AS customer_id,
		COALESCE(fn = 1, FALSE) AS is_fn_subscribed,
		COALESCE(active = 1, FALSE) AS is_active_communicator,
		COALESCE(NULLIF(UPPER(TRIM(club_member_status)), ''), 'UNKNOWN') AS club_member_status,
		CASE UPPER(TRIM(COALESCE(fashion_news_frequency, '')))
			WHEN 'REGULARLY' THEN 'Regularly'
			WHEN 'MONTHLY'	 THEN 'Monthly'
			ELSE 'None'
		END AS fashion_news_frequency,
		age::INT AS age,
		CASE
			WHEN age IS NULL		   THEN 'Unknown'
			WHEN age < 18			   THEN '<18'
			WHEN age BETWEEN 18 AND 24 THEN '18-24'
			WHEN age BETWEEN 25 AND 34 THEN '25-34'
			WHEN age BETWEEN 35 AND 44 THEN '35-44'
			WHEN age BETWEEN 45 AND 54 THEN '45-54'
			WHEN age BETWEEN 55 AND 64 THEN '55-64'
			ELSE '65+'
		END AS age_group,
		TRIM(postal_code) AS postal_code
	FROM 
		public.hm_customers_sample
)
SELECT * 
FROM 
	cleaned_customers;


-- 2. CLEANED ARTICLES
DROP TABLE IF EXISTS stg.stg_articles;

CREATE TABLE stg.stg_articles AS
WITH 
cleaned_articles AS (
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
SELECT * 
FROM 
	cleaned_articles;


-- 3. CLEANED TRANSACTIONS
DROP TABLE IF EXISTS stg.stg_transactions;

CREATE TABLE stg.stg_transactions AS
WITH 
cleaned_transactions AS (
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
SELECT * 
FROM 
	cleaned_transactions;


-- 4. POST-CLEANING VERIFICATION
SELECT 
	'stg_customers' AS table_name, 
	COUNT(*) AS row_count 
FROM 
	stg.stg_customers
UNION ALL
SELECT 
	'stg_articles', 
	COUNT(*) 
FROM 
	stg.stg_articles
UNION ALL
SELECT 
	'stg_transactions', 
	COUNT(*) 
FROM 
	stg.stg_transactions;

--5. TABLE CHECK
SELECT * 
FROM stg.stg_transactions 
LIMIT 5;

SELECT *
FROM stg.stg_customers
LIMIT 5;

SELECT *
FROM stg.stg_articles
LIMIT 5;