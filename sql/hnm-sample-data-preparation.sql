-- ============================================================================
--Create three schemas: stg, dwh, and dm.   
--Import dataset .csv
-- ============================================================================

-----------------------
--1. Create stg schema
-----------------------
DO
$$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM information_schema.schemata
        WHERE schema_name = 'stg'
    ) THEN
        CREATE SCHEMA stg;
    END IF;
END
$$;

-----------------------
--2. Create dwh schema
-----------------------
DO
$$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM information_schema.schemata
        WHERE schema_name = 'dwh'
    ) THEN
        CREATE SCHEMA dwh;
    END IF;
END
$$;

----------------------
--3. Create dm schema
----------------------
DO
$$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM information_schema.schemata
        WHERE schema_name = 'dm'
    ) THEN
        CREATE SCHEMA dm;
    END IF;
END
$$;

-------------------------
--4. Import dataset .csv
-------------------------
--[imported]

----------------------------
--5. Check impirted dataset
----------------------------
--[hm_transactions_sample]
SELECT
	t_dat,
	customer_id,
	article_id,
	price AS scaled_price,
	ROUND((price * 590)::numeric, 2) AS est_price_usd,
	sales_channel_id
FROM public.hm_transactions_sample
LIMIT 10;

--[hm_customers_sample]
SELECT *
FROM public.hm_customers_sample
LIMIT 10;

--[hm_articles_sample]
SELECT *
FROM public.hm_articles_sample
LIMIT 10;

