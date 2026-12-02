-- Retail Promotion Effectiveness & Customer Loyalty Intelligence
-- PostgreSQL 16; run with psql from the project directory in a NEW database.
-- Raw CSV files go in data/ (original filenames); results/ must exist.
-- Example: createdb retail_loyalty; psql -d retail_loyalty -f retail_promotion_analysis.sql
\set ON_ERROR_STOP on
\timing on

-- 1. Create isolated raw tables. IDs are identifiers, not measures.
CREATE SCHEMA retail_raw;
CREATE SCHEMA retail;
SET search_path = retail_raw, public;
CREATE TABLE campaign_desc(description text, campaign int, start_day int, end_day int);
CREATE TABLE campaign_table(description text, household_key int, campaign int);
CREATE TABLE causal_data(product_id bigint, store_id int, week_no int, display text, mailer text);
CREATE TABLE coupon(coupon_upc bigint, product_id bigint, campaign int);
CREATE TABLE coupon_redempt(household_key int, day int, coupon_upc bigint, campaign int);
CREATE TABLE hh_demographic(age_desc text, marital_status_code text, income_desc text, homeowner_desc text, hh_comp_desc text, household_size_desc text, kid_category_desc text, household_key int);
CREATE TABLE product(product_id bigint, manufacturer int, department text, brand text, commodity_desc text, sub_commodity_desc text, curr_size_of_product text);
CREATE TABLE transaction_data(household_key int, basket_id bigint, day int, product_id bigint, quantity int, sales_value numeric(14,2), store_id int, retail_disc numeric(14,2), trans_time int, week_no int, coupon_disc numeric(14,2), coupon_match_disc numeric(14,2));
\copy campaign_desc FROM 'data/campaign_desc.csv' CSV HEADER
\copy campaign_table FROM 'data/campaign_table.csv' CSV HEADER
\copy causal_data FROM 'data/causal_data.csv' CSV HEADER
\copy coupon FROM 'data/coupon.csv' CSV HEADER
\copy coupon_redempt FROM 'data/coupon_redempt.csv' CSV HEADER
\copy hh_demographic FROM 'data/hh_demographic.csv' CSV HEADER
\copy product FROM 'data/product.csv' CSV HEADER
\copy transaction_data FROM 'data/transaction_data.csv' CSV HEADER

-- 2. Inspect schema, first records and row counts before transforming.
\copy (SELECT table_name,column_name,data_type,ordinal_position FROM information_schema.columns WHERE table_schema='retail_raw' ORDER BY table_name,ordinal_position) TO 'results/schema.csv' CSV HEADER
SELECT * FROM campaign_desc LIMIT 5;
SELECT * FROM campaign_table LIMIT 5;
SELECT * FROM causal_data LIMIT 5;
SELECT * FROM coupon LIMIT 5;
SELECT * FROM coupon_redempt LIMIT 5;
SELECT * FROM hh_demographic LIMIT 5;
SELECT * FROM product LIMIT 5;
SELECT * FROM transaction_data LIMIT 5;
\copy (SELECT 'campaign_desc' AS table_name,count(*) AS rows FROM campaign_desc UNION ALL SELECT 'campaign_table',count(*) FROM campaign_table UNION ALL SELECT 'causal_data',count(*) FROM causal_data UNION ALL SELECT 'coupon',count(*) FROM coupon UNION ALL SELECT 'coupon_redempt',count(*) FROM coupon_redempt UNION ALL SELECT 'hh_demographic',count(*) FROM hh_demographic UNION ALL SELECT 'product',count(*) FROM product UNION ALL SELECT 'transaction_data',count(*) FROM transaction_data) TO 'results/row_counts.csv' CSV HEADER

-- 3. Profile missing values (all fields) and key uniqueness. Blank strings are distinct from SQL NULL.
CREATE TABLE retail.quality_missing(table_name text,column_name text,missing_rows bigint);
DO $$ DECLARE r record; BEGIN FOR r IN SELECT table_name,column_name FROM information_schema.columns WHERE table_schema='retail_raw' LOOP EXECUTE format('INSERT INTO retail.quality_missing SELECT %L,%L,count(*) FROM retail_raw.%I WHERE %I IS NULL OR btrim(%I::text) = ''''',r.table_name,r.column_name,r.table_name,r.column_name,r.column_name); END LOOP; END $$;
\copy retail.quality_missing TO 'results/missing_values.csv' CSV HEADER
-- Audit candidate keys; transaction records have no line ID, so exact repeated rows are not automatically removed.
\copy (SELECT 'campaign_desc' AS table_name,count(*) AS rows,count(DISTINCT campaign) AS distinct_candidate_keys FROM campaign_desc UNION ALL SELECT 'campaign_table',count(*),count(DISTINCT (household_key,campaign)) FROM campaign_table UNION ALL SELECT 'coupon',count(*),count(DISTINCT (coupon_upc,product_id,campaign)) FROM coupon UNION ALL SELECT 'coupon_redempt',count(*),count(DISTINCT (household_key,day,coupon_upc,campaign)) FROM coupon_redempt UNION ALL SELECT 'hh_demographic',count(*),count(DISTINCT household_key) FROM hh_demographic UNION ALL SELECT 'product',count(*),count(DISTINCT product_id) FROM product UNION ALL SELECT 'causal_data',count(*),count(DISTINCT (product_id,store_id,week_no)) FROM causal_data UNION ALL SELECT 'transaction_data (full row)',count(*),count(DISTINCT t) FROM transaction_data t) TO 'results/key_audit.csv' CSV HEADER
\copy (SELECT min(day) AS first_day,max(day) AS last_day,min(week_no) AS first_week,max(week_no) AS last_week,count(*) FILTER(WHERE quantity<=0) AS nonpositive_quantity,count(*) FILTER(WHERE sales_value<=0) AS nonpositive_sales,count(*) FILTER(WHERE retail_disc>0 OR coupon_disc>0 OR coupon_match_disc>0) AS positive_discount_sign,count(*) FILTER(WHERE trans_time<0 OR trans_time>2359 OR trans_time%100>=60) AS invalid_time FROM transaction_data) TO 'results/transaction_checks.csv' CSV HEADER
\copy (SELECT display,mailer,count(*) AS rows FROM causal_data GROUP BY display,mailer ORDER BY display,mailer) TO 'results/promo_codes.csv' CSV HEADER
\copy (SELECT count(*) FILTER(WHERE p.product_id IS NULL) AS unmatched_products,count(*) FILTER(WHERE d.household_key IS NULL) AS no_demographics FROM transaction_data t LEFT JOIN product p USING(product_id) LEFT JOIN hh_demographic d USING(household_key)) TO 'results/relationship_checks.csv' CSV HEADER

-- 4. Clean dimensions. Preserve raw data. A blank descriptive field becomes NULL, not a fabricated category.
CREATE TABLE retail.products AS SELECT product_id,manufacturer,NULLIF(btrim(department),'') AS department,brand,NULLIF(btrim(commodity_desc),'') AS commodity_desc,NULLIF(btrim(sub_commodity_desc),'') AS sub_commodity_desc,NULLIF(btrim(curr_size_of_product),'') AS curr_size_of_product FROM product;
ALTER TABLE retail.products ADD PRIMARY KEY(product_id);
CREATE TABLE retail.households AS SELECT DISTINCT household_key FROM transaction_data;
ALTER TABLE retail.households ADD PRIMARY KEY(household_key);
CREATE TABLE retail.demographics AS SELECT * FROM hh_demographic;
ALTER TABLE retail.demographics ADD PRIMARY KEY(household_key);
CREATE TABLE retail.campaigns AS SELECT * FROM campaign_desc WHERE start_day<=end_day;
ALTER TABLE retail.campaigns ADD PRIMARY KEY(campaign);
CREATE TABLE retail.assignments AS SELECT DISTINCT household_key,campaign FROM campaign_table;
ALTER TABLE retail.assignments ADD PRIMARY KEY(household_key,campaign);
CREATE TABLE retail.coupon_products AS SELECT DISTINCT coupon_upc,product_id,campaign FROM coupon;
ALTER TABLE retail.coupon_products ADD PRIMARY KEY(coupon_upc,product_id,campaign);
CREATE TABLE retail.redemptions AS SELECT DISTINCT household_key,day,coupon_upc,campaign FROM coupon_redempt;
-- Sale analysis uses positive quantity and positive recorded sales; zero-value items and reversals remain in raw.
CREATE TABLE retail.sales AS SELECT t.*, (retail_disc<0 OR coupon_disc<0 OR coupon_match_disc<0) AS discounted, -(retail_disc+coupon_disc+coupon_match_disc) AS recorded_discount FROM transaction_data t WHERE quantity>0 AND sales_value>0;
CREATE INDEX ON retail.sales(household_key,day);
CREATE INDEX ON retail.sales(product_id,store_id,week_no);
CREATE INDEX ON retail.sales(household_key,product_id,day);
CREATE INDEX ON retail.redemptions(household_key,campaign);
CREATE INDEX ON retail.coupon_products(campaign,coupon_upc);
-- Collapse exposure to its actual product-store-week grain before joining; never multiply sales by duplicate flags.
CREATE TABLE retail.exposure AS SELECT product_id,store_id,week_no,bool_or(display<>'0') AS displayed,bool_or(mailer<>'0') AS mailed FROM causal_data GROUP BY product_id,store_id,week_no;
ALTER TABLE retail.exposure ADD PRIMARY KEY(product_id,store_id,week_no);
ANALYZE retail.sales;
ANALYZE retail.exposure;
\copy (SELECT count(*) AS included_lines,sum(sales_value) AS included_sales,(SELECT count(*) FROM transaction_data)-count(*) AS excluded_lines,(SELECT sum(sales_value) FROM transaction_data) AS raw_net_sales FROM retail.sales) TO 'results/cleaning_reconciliation.csv' CSV HEADER

-- 5. Exploratory analysis: a basket is an order; a row is an item line.
\copy (SELECT count(*) AS sale_lines,count(DISTINCT household_key) AS households,count(DISTINCT basket_id) AS baskets,count(DISTINCT product_id) AS products,sum(sales_value) AS sales,sum(recorded_discount) AS recorded_discounts,round(sum(sales_value)/NULLIF(count(DISTINCT basket_id),0),2) AS mean_basket_value FROM retail.sales) TO 'results/overview.csv' CSV HEADER
\copy (SELECT week_no,count(DISTINCT household_key) AS active_households,count(DISTINCT basket_id) AS baskets,sum(sales_value) AS sales,sum(recorded_discount) AS discounts FROM retail.sales GROUP BY week_no ORDER BY week_no) TO 'results/weekly_sales.csv' CSV HEADER
\copy (SELECT coalesce(p.department,'Unknown') AS department,count(DISTINCT s.household_key) AS households,sum(s.sales_value) AS sales,round(100.0*sum(s.sales_value) FILTER(WHERE discounted)/NULLIF(sum(s.sales_value),0),2) AS discounted_sales_pct FROM retail.sales s LEFT JOIN retail.products p USING(product_id) GROUP BY 1 ORDER BY sales DESC) TO 'results/department_sales.csv' CSV HEADER

-- 6. Campaign performance. Compare equally long 28-day windows before and after campaign;
-- during is normalized by duration. Include zero-activity assigned households. No causal claims.
CREATE TABLE retail.campaign_household AS
SELECT a.campaign,a.household_key,c.description,c.start_day,c.end_day,
 coalesce(sum(s.sales_value) FILTER(WHERE s.day BETWEEN c.start_day-28 AND c.start_day-1),0) AS pre_sales,
 coalesce(sum(s.sales_value) FILTER(WHERE s.day BETWEEN c.start_day AND c.end_day),0) AS during_sales,
 coalesce(sum(s.sales_value) FILTER(WHERE s.day BETWEEN c.end_day+1 AND c.end_day+28),0) AS post_sales,
 count(DISTINCT s.basket_id) FILTER(WHERE s.day BETWEEN c.end_day+1 AND c.end_day+28) AS post_baskets,
 coalesce(sum(s.sales_value) FILTER(WHERE s.day BETWEEN c.end_day+1 AND c.end_day+28 AND NOT s.discounted),0) AS post_full_price_sales,
 EXISTS(SELECT 1 FROM retail.redemptions r WHERE r.household_key=a.household_key AND r.campaign=a.campaign AND r.day BETWEEN c.start_day AND c.end_day) AS redeemed
FROM retail.assignments a JOIN retail.campaigns c USING(campaign)
LEFT JOIN retail.sales s ON s.household_key=a.household_key AND s.day BETWEEN c.start_day-28 AND c.end_day+28
WHERE c.start_day-28 >= (SELECT min(day) FROM transaction_data) AND c.end_day+28 <= (SELECT max(day) FROM transaction_data)
GROUP BY a.campaign,a.household_key,c.description,c.start_day,c.end_day;
\copy (SELECT campaign,description,count(*) AS eligible_households,count(*) FILTER(WHERE redeemed) AS redeemers,round(100.0*avg(redeemed::int),2) AS household_redemption_pct,round(avg(pre_sales),2) AS mean_pre_28d_sales,round(avg(during_sales*28/(end_day-start_day+1)),2) AS mean_during_28d_equiv_sales,round(avg(post_sales),2) AS mean_post_28d_sales,round(avg(post_sales-pre_sales),2) AS mean_post_minus_pre,round(100.0*avg((post_baskets>0)::int),2) AS post_active_pct,round(avg(post_full_price_sales),2) AS mean_post_full_price_sales FROM retail.campaign_household GROUP BY campaign,description ORDER BY mean_post_minus_pre DESC) TO 'results/campaign_scorecard.csv' CSV HEADER
\copy (SELECT campaign,redeemed,count(*) AS households,round(avg(pre_sales),2) AS pre_mean,round(avg(post_sales),2) AS post_mean,round(avg(post_sales-pre_sales),2) AS change_mean,round(avg(post_full_price_sales),2) AS post_full_price_mean FROM retail.campaign_household GROUP BY campaign,redeemed ORDER BY campaign,redeemed) TO 'results/campaign_redeemer_comparison.csv' CSV HEADER
\copy (SELECT c.campaign,c.start_day,c.end_day, count(a.household_key) AS assigned_households, CASE WHEN c.start_day-28<(SELECT min(day) FROM transaction_data) OR c.end_day+28>(SELECT max(day) FROM transaction_data) THEN 'Incomplete follow-up' ELSE 'Eligible' END AS status FROM retail.campaigns c LEFT JOIN retail.assignments a USING(campaign) GROUP BY c.campaign,c.start_day,c.end_day ORDER BY c.campaign) TO 'results/campaign_coverage.csv' CSV HEADER

-- 7. Coupon follow-up: coupon codes may map to multiple eligible products. Identify purchased eligible items on redemption day,
-- not a guaranteed one-to-one coupon allocation. Follow each household-product once from its first observed redemption-linked purchase.
CREATE TABLE retail.coupon_anchor AS SELECT r.household_key,s.product_id,min(r.day) AS anchor_day FROM retail.redemptions r JOIN retail.coupon_products cp USING(campaign,coupon_upc) JOIN retail.sales s ON s.household_key=r.household_key AND s.product_id=cp.product_id AND s.day=r.day WHERE s.coupon_disc<0 GROUP BY r.household_key,s.product_id;
CREATE TABLE retail.coupon_followup AS SELECT a.household_key,a.product_id,a.anchor_day, EXISTS(SELECT 1 FROM retail.sales s WHERE s.household_key=a.household_key AND s.product_id=a.product_id AND s.day<a.anchor_day) AS previously_purchased, EXISTS(SELECT 1 FROM retail.sales s WHERE s.household_key=a.household_key AND s.product_id=a.product_id AND s.day BETWEEN a.anchor_day+1 AND a.anchor_day+56) AS repeat_56d, EXISTS(SELECT 1 FROM retail.sales s WHERE s.household_key=a.household_key AND s.product_id=a.product_id AND s.day BETWEEN a.anchor_day+1 AND a.anchor_day+56 AND NOT s.discounted) AS full_price_repeat_56d FROM retail.coupon_anchor a WHERE a.anchor_day+56<=(SELECT max(day) FROM transaction_data);
\copy (SELECT previously_purchased,count(*) AS eligible_household_products,count(*) FILTER(WHERE repeat_56d) AS repeats,count(*) FILTER(WHERE full_price_repeat_56d) AS full_price_repeats,round(100.0*avg(repeat_56d::int),2) AS repeat_pct,round(100.0*avg(full_price_repeat_56d::int),2) AS full_price_repeat_pct FROM retail.coupon_followup GROUP BY previously_purchased ORDER BY previously_purchased) TO 'results/coupon_followup.csv' CSV HEADER
\copy (SELECT p.department,count(*) AS eligible_household_products,round(100.0*avg(f.repeat_56d::int),2) AS repeat_pct,round(100.0*avg(f.full_price_repeat_56d::int),2) AS full_price_repeat_pct FROM retail.coupon_followup f LEFT JOIN retail.products p USING(product_id) GROUP BY p.department HAVING count(*)>=30 ORDER BY full_price_repeat_pct DESC) TO 'results/coupon_department.csv' CSV HEADER

-- 8. Discount dependency: segment by observed sales share; thresholds descriptive, not a churn model.
CREATE TABLE retail.household_metrics AS SELECT household_key,count(DISTINCT basket_id) AS baskets,sum(sales_value) AS sales,coalesce(sum(sales_value) FILTER(WHERE discounted),0)/sum(sales_value) AS discount_share,sum(sales_value) FILTER(WHERE day<=355) AS first_period_sales,sum(sales_value) FILTER(WHERE day BETWEEN 356 AND 710) AS second_period_sales FROM retail.sales GROUP BY household_key;
CREATE VIEW retail.segments AS SELECT *,CASE WHEN discount_share>=0.75 THEN 'High (75%+)' WHEN discount_share>=0.40 THEN 'Medium (40-<75%)' ELSE 'Low (<40%)' END AS segment FROM retail.household_metrics;
\copy (SELECT segment,count(*) AS households,round(avg(sales),2) AS mean_sales,round(avg(baskets),2) AS mean_baskets,round(100*avg(discount_share),2) AS mean_discount_share_pct,round(avg(coalesce(second_period_sales,0)-coalesce(first_period_sales,0)),2) AS mean_equal_period_change FROM retail.segments GROUP BY segment ORDER BY mean_discount_share_pct DESC) TO 'results/customer_segments.csv' CSV HEADER
\copy (SELECT coalesce(d.income_desc,'Not recorded') AS income_band,count(*) AS households,round(avg(m.sales),2) AS mean_sales,round(100*avg(m.discount_share),2) AS mean_discount_share_pct FROM retail.household_metrics m LEFT JOIN retail.demographics d USING(household_key) GROUP BY 1 ORDER BY households DESC) TO 'results/income_segments.csv' CSV HEADER

-- 9. Product-store-week promotion context: distinguish unmatched records from observed no-promotion.
-- Exposure describes store advertising/display, not proof each shopper saw it.
CREATE TABLE retail.exposure_sales AS SELECT CASE WHEN e.product_id IS NULL THEN 'No exposure record' WHEN e.displayed AND e.mailed THEN 'Both' WHEN e.displayed THEN 'Display only' WHEN e.mailed THEN 'Mailer only' ELSE 'Neither recorded' END AS exposure_type,count(*) AS lines,sum(s.sales_value) AS sales,count(DISTINCT s.basket_id) AS baskets FROM retail.sales s LEFT JOIN retail.exposure e USING(product_id,store_id,week_no) GROUP BY 1;
\copy retail.exposure_sales TO 'results/exposure_sales.csv' CSV HEADER

-- 10. Validation: compare join totals and ensure subset numerators do not exceed denominators.
\copy (SELECT 'Exposure join line reconciliation' AS check_name,(SELECT sum(lines) FROM retail.exposure_sales)=(SELECT count(*) FROM retail.sales) AS passed UNION ALL SELECT 'Exposure join sales reconciliation',(SELECT sum(sales) FROM retail.exposure_sales)=(SELECT sum(sales_value) FROM retail.sales) UNION ALL SELECT 'Full-price repeat implies repeat',NOT EXISTS(SELECT 1 FROM retail.coupon_followup WHERE full_price_repeat_56d AND NOT repeat_56d) UNION ALL SELECT 'Campaign household uniqueness',count(*)=count(DISTINCT (campaign,household_key)) FROM retail.campaign_household UNION ALL SELECT 'Customer segmentation reconciliation',(SELECT count(*) FROM retail.household_metrics)=(SELECT count(DISTINCT household_key) FROM retail.sales)) TO 'results/validation.csv' CSV HEADER

-- 11. Additional decision tables. Rank campaigns using a window function, avoiding small-group overinterpretation.
\copy (WITH scores AS (SELECT campaign,description,count(*) AS assigned_households,round(avg(post_sales-pre_sales),2) AS mean_change,round(100.0*avg((post_baskets>0)::int),2) AS post_active_pct,round(100.0*avg(redeemed::int),2) AS redeemed_pct FROM retail.campaign_household GROUP BY campaign,description HAVING count(*)>=30) SELECT dense_rank() OVER(ORDER BY mean_change DESC) AS change_rank,* FROM scores ORDER BY change_rank,campaign) TO 'results/campaign_ranking.csv' CSV HEADER
-- Coupon-level anchors are distinct within campaign, coupon, household and product. Multiple eligible products can match.
CREATE TABLE retail.coupon_code_anchor AS SELECT r.campaign,r.coupon_upc,r.household_key,s.product_id,min(r.day) AS anchor_day FROM retail.redemptions r JOIN retail.coupon_products cp USING(campaign,coupon_upc) JOIN retail.sales s ON s.household_key=r.household_key AND s.product_id=cp.product_id AND s.day=r.day WHERE s.coupon_disc<0 GROUP BY r.campaign,r.coupon_upc,r.household_key,s.product_id;
\copy (WITH followup AS (SELECT a.*,EXISTS(SELECT 1 FROM retail.sales s WHERE s.household_key=a.household_key AND s.product_id=a.product_id AND s.day BETWEEN a.anchor_day+1 AND a.anchor_day+56 AND NOT s.discounted) AS no_discount_repeat FROM retail.coupon_code_anchor a WHERE a.anchor_day+56<=(SELECT max(day) FROM transaction_data)), counts AS (SELECT campaign,coupon_upc,count(DISTINCT household_key) AS redeemed_households FROM retail.redemptions GROUP BY campaign,coupon_upc), outcomes AS (SELECT campaign,coupon_upc,count(*) AS eligible_linked_products,count(*) FILTER(WHERE no_discount_repeat) AS no_discount_repeats FROM followup GROUP BY campaign,coupon_upc) SELECT c.*,o.eligible_linked_products,o.no_discount_repeats,round(100.0*o.no_discount_repeats/NULLIF(o.eligible_linked_products,0),2) AS no_discount_repeat_pct FROM counts c LEFT JOIN outcomes o USING(campaign,coupon_upc) ORDER BY redeemed_households DESC,campaign,coupon_upc) TO 'results/coupon_code_scorecard.csv' CSV HEADER
-- Week-over-week revenue changes use actual sequence numbers, not assumed dates.
\copy (WITH weeks AS (SELECT week_no,sum(sales_value) AS sales FROM retail.sales GROUP BY week_no), compared AS (SELECT week_no,sales,lag(sales) OVER(ORDER BY week_no) AS prior_week_sales FROM weeks) SELECT *,round(100*(sales-prior_week_sales)/NULLIF(prior_week_sales,0),2) AS week_on_week_pct FROM compared ORDER BY week_no) TO 'results/weekly_change.csv' CSV HEADER
