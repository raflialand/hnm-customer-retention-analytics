-- ============================================================================
-- STEP 3: BUILD dwh STAR SCHEMA (4 DIMENSIONS + 1 FACT + CONSTRAINTS/INDEXES)
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS dwh;

-- Drop in dependency order so the script can be re-run cleanly
DROP TABLE IF EXISTS dwh.fact_sales;
DROP TABLE IF EXISTS dwh.dim_customers;
DROP TABLE IF EXISTS dwh.dim_articles;
DROP TABLE IF EXISTS dwh.dim_date;
DROP TABLE IF EXISTS dwh.dim_sales_channel;

-- 1. DIM_CUSTOMERS
CREATE TABLE dwh.dim_customers AS
SELECT
	customer_id::VARCHAR(64) AS customer_id,
	is_fn_subscribed,
	is_active_communicator,
	club_member_status::VARCHAR(20) AS club_member_status,
	fashion_news_frequency::VARCHAR(20) AS fashion_news_frequency,
	age,
	age_group::VARCHAR(15) AS age_group,
	CASE age_group
		WHEN '<18'     THEN 1
		WHEN '18-24'   THEN 2
		WHEN '25-34'   THEN 3
		WHEN '35-44'   THEN 4
		WHEN '45-54'   THEN 5
		WHEN '55-64'   THEN 6
		WHEN '65+'     THEN 7
		ELSE 8
	END AS age_group_sort,
	postal_code::VARCHAR(64) AS postal_code
FROM 
	stg.stg_customers;

ALTER TABLE dwh.dim_customers
	ADD CONSTRAINT pk_dim_customers PRIMARY KEY (customer_id);


-- 2. DIM_ARTICLES
CREATE TABLE dwh.dim_articles AS
SELECT
	article_id,
	product_code,
	prod_name,
	product_type_name,
	product_group_name,
	graphical_appearance_name,
	colour_group_name,
	perceived_colour_master_name,
	department_name,
	index_name,
	index_group_name,
	section_name,
	garment_group_name,
	detail_desc
FROM 
	stg.stg_articles;

ALTER TABLE dwh.dim_articles
	ADD CONSTRAINT pk_dim_articles PRIMARY KEY (article_id);


-- 3. DIM_SALES_CHANNEL
CREATE TABLE dwh.dim_sales_channel (
	sales_channel_id INT PRIMARY KEY,
	channel_name     VARCHAR(20) NOT NULL
);

INSERT INTO dwh.dim_sales_channel (sales_channel_id, channel_name)
VALUES
	(1, 'In-Store'),
	(2, 'Online');


-- 4. DIM_DATE (Continuous calendar across transaction date range)
CREATE TABLE dwh.dim_date AS
WITH date_bounds AS (
	SELECT
		MIN(transaction_date) AS min_date,
		MAX(transaction_date) AS max_date
	FROM 
		stg.stg_transactions
),
date_series AS (
	SELECT 
		generate_series(min_date, max_date, INTERVAL '1 day')::DATE AS full_date
	FROM 
		date_bounds
)
SELECT
	TO_CHAR(full_date, 'YYYYMMDD')::INT AS date_key,
	full_date,
	EXTRACT(YEAR FROM full_date)::INT AS year,
	EXTRACT(QUARTER FROM full_date)::INT AS quarter,
	TO_CHAR(full_date, 'YYYY-"Q"Q') AS year_quarter,
	EXTRACT(MONTH FROM full_date)::INT AS month,
	TO_CHAR(full_date, 'FMMonth') AS month_name,
	TO_CHAR(full_date, 'YYYY-MM') AS year_month,
	EXTRACT(ISODOW FROM full_date)::INT AS day_of_week,
	TO_CHAR(full_date, 'FMDay') AS day_name,
	EXTRACT(ISODOW FROM full_date) IN (6, 7) AS is_weekend,
	CASE
		WHEN EXTRACT(MONTH FROM full_date) IN (12, 1, 2) THEN 'Winter'
		WHEN EXTRACT(MONTH FROM full_date) IN (3, 4, 5)  THEN 'Spring'
		WHEN EXTRACT(MONTH FROM full_date) IN (6, 7, 8)  THEN 'Summer'
		ELSE 'Autumn'
	END AS season,
	CASE
		WHEN full_date < DATE '2020-03-01' THEN 'Pre-COVID'
		ELSE 'COVID-19'
	END AS covid_period
FROM 
	date_series;

ALTER TABLE dwh.dim_date
	ADD CONSTRAINT pk_dim_date PRIMARY KEY (date_key),
	ADD CONSTRAINT uq_dim_date_full_date UNIQUE (full_date);


-- 5. FACT_SALES (Grain = 1 purchased item)
CREATE TABLE dwh.fact_sales AS
WITH priced_sales AS (
	SELECT
		transaction_id,
		basket_id,
		TO_CHAR(transaction_date, 'YYYYMMDD')::INT AS date_key,
		transaction_date,
		customer_id::VARCHAR(64) AS customer_id,
		article_id,
		sales_channel_id,
		raw_price,
		est_price_usd::NUMERIC(10, 2) AS est_price_usd,
		MAX(est_price_usd) OVER (PARTITION BY article_id)::NUMERIC(10, 2) AS article_max_price_usd
	FROM 
		stg.stg_transactions
)
SELECT
	transaction_id,
	basket_id,
	date_key,
	transaction_date,
	customer_id,
	article_id,
	sales_channel_id,
	raw_price,
	est_price_usd,
	article_max_price_usd,
	ROUND(
		100.0 * (article_max_price_usd - est_price_usd) / NULLIF(article_max_price_usd, 0), 
		2
	)::NUMERIC(5, 2) AS est_discount_pct
FROM 
	priced_sales;

-- Primary Key, Foreign Keys & Performance Indexes on fact_sales
ALTER TABLE dwh.fact_sales
	ADD CONSTRAINT pk_fact_sales PRIMARY KEY (transaction_id),
	ADD CONSTRAINT fk_fact_date		 FOREIGN KEY (date_key)			REFERENCES dwh.dim_date (date_key),
	ADD CONSTRAINT fk_fact_customer	 FOREIGN KEY (customer_id)		REFERENCES dwh.dim_customers (customer_id),
	ADD CONSTRAINT fk_fact_article	 FOREIGN KEY (article_id		REFERENCES dwh.dim_articles (article_id),
	ADD CONSTRAINT fk_fact_channel	 FOREIGN KEY (sales_channel_id) REFERENCES dwh.dim_sales_channel (sales_channel_id);

CREATE INDEX idx_fact_sales_date_key	ON dwh.fact_sales (date_key);
CREATE INDEX idx_fact_sales_customer_id ON dwh.fact_sales (customer_id);
CREATE INDEX idx_fact_sales_article_id	ON dwh.fact_sales (article_id);
CREATE INDEX idx_fact_sales_channel_id	ON dwh.fact_sales (sales_channel_id);
CREATE INDEX idx_fact_sales_basket_id	ON dwh.fact_sales (basket_id);


-- 6. VERIFY ROW COUNTS
SELECT 'dim_customers' AS table_name, COUNT(*) AS row_count FROM dwh.dim_customers
UNION ALL
SELECT 'dim_articles', COUNT(*) FROM dwh.dim_articles
UNION ALL
SELECT 'dim_sales_channel', COUNT(*) FROM dwh.dim_sales_channel
UNION ALL
SELECT 'dim_date', COUNT(*) FROM dwh.dim_date
UNION ALL
SELECT 'fact_sales', COUNT(*) FROM dwh.fact_sales;