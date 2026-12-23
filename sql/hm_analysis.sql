/* =====================================================================
   H&M SALES ANALYSIS: WHY DID SALES FALL?
   Author : Rahul Ballidav
   Tool   : MySQL 8.0 (run in MySQL Workbench)
   Data   : H&M Personalized Fashion Recommendations (Kaggle)
            1-in-16 customer sample: 85,405 customers, 1,981,580 sales rows

   Year 1 = 2018-09-20 to 2019-09-19
   Year 2 = 2019-09-20 to 2020-09-19
   One "order" = one customer on one day (the data has no order ID).
   Prices in the data are scaled by H&M, so sales = "Sales Value Index".

   HOW TO USE THIS FILE
   - Run it section by section, not all at once.
   - In Workbench, select the lines of one section and click the first
     lightning-bolt icon. Ctrl+Enter runs only the one statement under
     your cursor.
   - Every query that touches the big transactions table can take a
     while. If Workbench shows "Error 2013: Lost connection", do NOT run
     the statement again. Wait a few minutes and check the row count.
   ===================================================================== */


/* =====================================================================
   SECTION 1: CREATE THE DATABASE AND TABLES
   ===================================================================== */

CREATE DATABASE IF NOT EXISTS hm_project
  CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
USE hm_project;

-- Products. article_id is TEXT on purpose: it has leading zeros (0108775015).
CREATE TABLE IF NOT EXISTS articles (
  article_id                   CHAR(10) PRIMARY KEY,
  product_code                 CHAR(7),
  prod_name                    VARCHAR(255),
  product_type_name            VARCHAR(100),
  product_group_name           VARCHAR(100),
  graphical_appearance_name    VARCHAR(100),
  colour_group_name            VARCHAR(100),
  perceived_colour_master_name VARCHAR(100),
  department_name              VARCHAR(100),
  index_name                   VARCHAR(100),
  index_group_name             VARCHAR(100),
  section_name                 VARCHAR(100),
  garment_group_name           VARCHAR(100)
);

-- Customers. age can be empty (NULL) because we did not guess missing ages.
CREATE TABLE IF NOT EXISTS customers (
  customer_id            CHAR(64) PRIMARY KEY,
  FN                     TINYINT,
  Active                 TINYINT,
  club_member_status     VARCHAR(30),
  fashion_news_frequency VARCHAR(30),
  age                    TINYINT UNSIGNED NULL,
  postal_code            CHAR(64)
);

-- Sales. One row = one item bought.
CREATE TABLE IF NOT EXISTS transactions (
  t_dat            DATE,
  customer_id      CHAR(64),
  article_id       CHAR(10),
  price            DOUBLE,
  sales_channel_id TINYINT
);


/* =====================================================================
   SECTION 2: LOAD THE CLEANED FILES
   MySQL only reads files from the folder shown by this command:
   ===================================================================== */

SHOW VARIABLES LIKE 'secure_file_priv';

/* Copy articles_clean.csv, customers_clean.csv and transactions_sample.csv
   into that folder first. On my PC it was:
   C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/

   WARNING: run each load ONCE. Before re-running a load, check the row
   count. If the table already has rows, empty it first with TRUNCATE.
   (Keep the TRUNCATE lines commented out so they never run by accident.) */

-- TRUNCATE TABLE articles;
LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/articles_clean.csv'
INTO TABLE articles CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\r\n' IGNORE 1 LINES;
-- (\r\n is the Windows line ending. Use '\n' if your files were made on Mac/Linux.)

-- TRUNCATE TABLE customers;
LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/customers_clean.csv'
INTO TABLE customers CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n' IGNORE 1 LINES
(customer_id, @fn, @active, club_member_status, fashion_news_frequency, @age, @postal)
SET FN          = NULLIF(@fn, ''),
    Active      = NULLIF(@active, ''),
    age         = NULLIF(@age, ''),
    postal_code = TRIM(TRAILING '\r' FROM @postal);

-- TRUNCATE TABLE transactions;
-- This one is big (about 219 MB). It can take a few minutes and Workbench
-- may show error 2013 even though the load keeps running on the server.
LOAD DATA INFILE 'C:/ProgramData/MySQL/MySQL Server 8.0/Uploads/transactions_sample.csv'
INTO TABLE transactions CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n' IGNORE 1 LINES
(t_dat, customer_id, article_id, price, @ch)
SET sales_channel_id = TRIM(TRAILING '\r' FROM @ch);


/* =====================================================================
   SECTION 3: DATA QUALITY CHECKS
   Always check the data before analysing it.
   ===================================================================== */

-- 3.1 Row counts. Expected: articles 105,542 | customers 85,405 | transactions 1,981,580
-- (If transactions shows double or triple, the load ran more than once.)
SELECT 'articles' AS table_name, COUNT(*) AS row_count FROM articles
UNION ALL SELECT 'customers',    COUNT(*) FROM customers
UNION ALL SELECT 'transactions', COUNT(*) FROM transactions;

-- 3.2 Sales rows that have no matching product. Expected: 0
SELECT COUNT(*) AS sales_without_product
FROM transactions t
LEFT JOIN articles a ON t.article_id = a.article_id
WHERE a.article_id IS NULL;

-- 3.3 Sales rows that have no matching customer. Expected: 0
SELECT COUNT(*) AS sales_without_customer
FROM transactions t
LEFT JOIN customers c ON t.customer_id = c.customer_id
WHERE c.customer_id IS NULL;

-- 3.4 Date range, number of buyers, products sold and total sales
-- Expected: 2018-09-20 to 2020-09-22 | 84,780 buyers | 79,988 products | 55,216.96
SELECT MIN(t_dat) AS first_day,
       MAX(t_dat) AS last_day,
       COUNT(DISTINCT customer_id) AS buyers,
       COUNT(DISTINCT article_id)  AS products_sold,
       ROUND(SUM(price), 2)        AS total_sales_index
FROM transactions;


/* =====================================================================
   SECTION 4: HELPER VIEWS
   ===================================================================== */

-- 4.1 Sales for exactly two 12-month years, with a Year 1 / Year 2 tag.
-- (The last 3 days of the data are left out so both years are equal length.)
CREATE OR REPLACE VIEW v_sales AS
SELECT t.t_dat, t.customer_id, t.article_id, t.price, t.sales_channel_id,
       CASE WHEN t.t_dat <= '2019-09-19' THEN 'Year 1' ELSE 'Year 2' END AS period
FROM transactions t
WHERE t.t_dat BETWEEN '2018-09-20' AND '2020-09-19';

-- 4.2 Sales joined to product and customer details, with age bands.
CREATE OR REPLACE VIEW v_base AS
SELECT s.t_dat,
       s.customer_id,
       DATE_FORMAT(s.t_dat, '%Y-%m-01') AS month_start,
       s.period,
       a.index_group_name,
       a.product_group_name,
       s.sales_channel_id AS channel,
       CASE WHEN c.age IS NULL THEN 'Unknown'
            WHEN c.age < 20 THEN 'Under 20'
            WHEN c.age < 30 THEN '20-29'
            WHEN c.age < 40 THEN '30-39'
            WHEN c.age < 50 THEN '40-49'
            WHEN c.age < 60 THEN '50-59'
            ELSE '60+' END AS age_band,
       s.price
FROM v_sales s
JOIN articles  a ON s.article_id  = a.article_id
JOIN customers c ON s.customer_id = c.customer_id;

-- Check: should return 1,975,292
SELECT COUNT(*) AS rows_in_v_base FROM v_base;


/* =====================================================================
   SECTION 5: ANALYSIS
   ===================================================================== */

-- Q1. Monthly sales trend (25 rows)
-- Note: Sep 2018 and Sep 2020 are partial months.
SELECT DATE_FORMAT(t_dat, '%Y-%m') AS month,
       COUNT(*)                    AS items_sold,
       COUNT(DISTINCT customer_id) AS buyers,
       ROUND(SUM(price), 2)        AS sales_index
FROM transactions
GROUP BY month
ORDER BY month;

-- Q2. Year 1 vs Year 2: the four drivers of sales
-- Sales = buyers x orders per buyer x items per order x price per item
WITH totals AS (
  SELECT period,
         COUNT(DISTINCT customer_id)         AS buyers,
         COUNT(DISTINCT customer_id, t_dat)  AS orders,
         COUNT(*)                            AS items,
         SUM(price)                          AS sales
  FROM v_sales
  GROUP BY period
)
SELECT period,
       buyers,
       orders,
       items,
       ROUND(sales, 2)            AS sales_index,
       ROUND(orders / buyers, 2)  AS orders_per_buyer,
       ROUND(items / orders, 2)   AS items_per_order,
       ROUND(sales / items, 5)    AS price_per_item
FROM totals
ORDER BY period;
-- Result: buyers -1.0%, orders per buyer -5.3%, items per order -5.7%,
--         price per item +2.5%, sales -9.5%

-- Q3. Which product groups drove the change?
-- (To look at other levels, replace product_group_name with index_group_name
--  or add product_type_name from the articles table.)
SELECT a.product_group_name,
       ROUND(SUM(CASE WHEN s.period = 'Year 1' THEN s.price END), 2) AS year1,
       ROUND(SUM(CASE WHEN s.period = 'Year 2' THEN s.price END), 2) AS year2,
       ROUND((SUM(CASE WHEN s.period = 'Year 2' THEN s.price END) /
              SUM(CASE WHEN s.period = 'Year 1' THEN s.price END) - 1) * 100, 1) AS pct_change
FROM v_sales s
JOIN articles a ON s.article_id = a.article_id
GROUP BY a.product_group_name
ORDER BY year2 DESC;

-- Q4. Sales channel 1 vs channel 2
SELECT sales_channel_id,
       period,
       COUNT(*)                    AS items,
       COUNT(DISTINCT customer_id) AS buyers,
       ROUND(SUM(price), 2)        AS sales_index
FROM v_sales
GROUP BY sales_channel_id, period
ORDER BY sales_channel_id, period;

-- Q5. Which age groups drove the change?
SELECT age_band,
       period,
       COUNT(DISTINCT customer_id) AS buyers,
       ROUND(SUM(price), 2)        AS sales_index
FROM v_base
GROUP BY age_band, period
ORDER BY age_band, period;

-- Q6. Retained, lost and new customers
-- Retained = bought in both years | Lost = only Year 1 | New = only Year 2
WITH cust AS (
  SELECT customer_id,
         SUM(CASE WHEN period = 'Year 1' THEN price ELSE 0 END) AS y1,
         SUM(CASE WHEN period = 'Year 2' THEN price ELSE 0 END) AS y2
  FROM v_sales
  GROUP BY customer_id
)
SELECT CASE WHEN y1 > 0 AND y2 > 0 THEN 'Retained'
            WHEN y1 > 0            THEN 'Lost'
            ELSE 'New' END       AS segment,
       COUNT(*)                  AS customers,
       ROUND(SUM(y1), 2)         AS year1_sales,
       ROUND(SUM(y2), 2)         AS year2_sales
FROM cust
GROUP BY segment;
-- Result: retained customers spent 11.8% less. New customers roughly
-- replaced the sales of lost customers, so the drop sits with loyal customers.

-- Q7. Do a few customers drive most of the sales? (10 equal groups, uses a window function)
WITH c AS (
  SELECT customer_id, SUM(price) AS total
  FROM v_sales
  GROUP BY customer_id
),
r AS (
  SELECT total, NTILE(10) OVER (ORDER BY total DESC) AS decile
  FROM c
)
SELECT decile,
       COUNT(*)                                             AS customers,
       ROUND(SUM(total), 2)                                 AS sales,
       ROUND(100 * SUM(total) / SUM(SUM(total)) OVER (), 1) AS pct_of_sales
FROM r
GROUP BY decile
ORDER BY decile;
-- Result: the top 10% of customers give about 51% of sales.

-- Q8. Top 10 products by sales
SELECT a.article_id, a.prod_name, a.product_type_name,
       COUNT(*)              AS items_sold,
       ROUND(SUM(s.price), 2) AS sales_index
FROM v_sales s
JOIN articles a ON s.article_id = a.article_id
GROUP BY a.article_id, a.prod_name, a.product_type_name
ORDER BY sales_index DESC
LIMIT 10;
-- Result: the best single product is only about 0.2% of sales, so there is
-- no "hero product" to fix. The change is broad customer behaviour.


/* =====================================================================
   SECTION 6: SUMMARY TABLE FOR EXCEL AND TABLEAU
   One row per month, year, product group, channel and age band.
   It is built in 25 small monthly steps, because one big query over
   2 million rows ran longer than MySQL Workbench waits (error 2013).
   Run this table creation ONCE, then run each INSERT ONCE.
   ===================================================================== */

DROP TABLE IF EXISTS hm_sales_summary;
CREATE TABLE hm_sales_summary (
  month_start        DATE,
  period             VARCHAR(10),
  index_group_name   VARCHAR(100),
  product_group_name VARCHAR(100),
  channel            TINYINT,
  age_band           VARCHAR(10),
  items_sold         INT,
  sales_index        DOUBLE
);

INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2018-09-20' AND '2018-09-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2018-10-01' AND '2018-10-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2018-11-01' AND '2018-11-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2018-12-01' AND '2018-12-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-01-01' AND '2019-01-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-02-01' AND '2019-02-28' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-03-01' AND '2019-03-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-04-01' AND '2019-04-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-05-01' AND '2019-05-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-06-01' AND '2019-06-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-07-01' AND '2019-07-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-08-01' AND '2019-08-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-09-01' AND '2019-09-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-10-01' AND '2019-10-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-11-01' AND '2019-11-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2019-12-01' AND '2019-12-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-01-01' AND '2020-01-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-02-01' AND '2020-02-29' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-03-01' AND '2020-03-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-04-01' AND '2020-04-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-05-01' AND '2020-05-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-06-01' AND '2020-06-30' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-07-01' AND '2020-07-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-08-01' AND '2020-08-31' GROUP BY 1,2,3,4,5,6;
INSERT INTO hm_sales_summary SELECT month_start, period, index_group_name, product_group_name, channel, age_band, COUNT(*), ROUND(SUM(price),4) FROM v_base WHERE t_dat BETWEEN '2020-09-01' AND '2020-09-19' GROUP BY 1,2,3,4,5,6;

-- Check after all 25 inserts. Expected: 25 months | 1,975,292 items | about 54,988.75
SELECT COUNT(DISTINCT month_start) AS months,
       SUM(items_sold)             AS items,
       ROUND(SUM(sales_index), 2)  AS total_sales
FROM hm_sales_summary;

-- Export for Excel and Tableau: in Workbench, right-click the table
-- hm_sales_summary > Table Data Export Wizard > CSV.
-- (Exporting from the result grid can cut the file short.)
SELECT * FROM hm_sales_summary;

-- END OF SCRIPT
-- rahulballidav

