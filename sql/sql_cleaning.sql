-- ============================================================================
-- QuickKart Analytics — 01_schema.sql
-- Creates the quickkart database and 6 tables with FKs + indexes.
-- Run this FIRST. Idempotent: safe to re-run (drops + recreates).
-- ============================================================================

DROP DATABASE IF EXISTS quickkart;
CREATE DATABASE quickkart
  DEFAULT CHARACTER SET utf8mb4
  DEFAULT COLLATE utf8mb4_unicode_ci;

USE quickkart;

-- ----------------------------------------------------------------------------
-- 1. customers  (25,000 rows expected)
-- ----------------------------------------------------------------------------
CREATE TABLE customers (
  customer_id   VARCHAR(10)   NOT NULL,
  signup_date   DATE          NOT NULL,
  city          VARCHAR(50)   NOT NULL,
  state         VARCHAR(50)   NOT NULL,
  segment       ENUM('Budget','Value','Premium') NOT NULL,
  PRIMARY KEY (customer_id),
  KEY idx_customers_city (city),
  KEY idx_customers_segment (segment)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 2. sellers  (400 rows expected)
-- ----------------------------------------------------------------------------
CREATE TABLE sellers (
  seller_id     VARCHAR(10)   NOT NULL,
  seller_name   VARCHAR(100)  NOT NULL,
  primary_city  VARCHAR(50)   NOT NULL,
  rating        DECIMAL(3,1)  NOT NULL,
  PRIMARY KEY (seller_id),
  KEY idx_sellers_city (primary_city)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 3. products  (3,000 rows expected)
-- ----------------------------------------------------------------------------
CREATE TABLE products (
  product_id    VARCHAR(10)   NOT NULL,
  category      VARCHAR(50)   NOT NULL,
  subcategory   VARCHAR(50)   NOT NULL,
  base_price    DECIMAL(10,2) NOT NULL,
  PRIMARY KEY (product_id),
  KEY idx_products_category (category)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 4. orders  (100,000 rows expected)
-- ----------------------------------------------------------------------------
CREATE TABLE orders (
  order_id                  VARCHAR(12)  NOT NULL,
  customer_id               VARCHAR(10)  NOT NULL,
  created_at                DATETIME     NOT NULL,
  status                    ENUM('Delivered','Shipped','Cancelled','Returned') NOT NULL,
  payment_method            VARCHAR(20)  NOT NULL,
  promised_delivery_date    DATE         NOT NULL,
  is_fast_delivery_eligible TINYINT(1)   NOT NULL,
  PRIMARY KEY (order_id),
  KEY idx_orders_customer  (customer_id),
  KEY idx_orders_status    (status),
  KEY idx_orders_created   (created_at),
  CONSTRAINT fk_orders_customer
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 5. order_items  (169,929 rows expected)
-- ----------------------------------------------------------------------------
CREATE TABLE order_items (
  order_item_id     VARCHAR(12)   NOT NULL,
  order_id          VARCHAR(12)   NOT NULL,
  product_id        VARCHAR(10)   NOT NULL,
  seller_id         VARCHAR(10)   NOT NULL,
  quantity          INT           NOT NULL,
  unit_price        DECIMAL(10,2) NOT NULL,
  discount_pct      DECIMAL(5,4)  NOT NULL,
  platform_fee_pct  DECIMAL(5,4)  NOT NULL,
  PRIMARY KEY (order_item_id),
  KEY idx_items_order   (order_id),
  KEY idx_items_product (product_id),
  KEY idx_items_seller  (seller_id),
  CONSTRAINT fk_items_order   FOREIGN KEY (order_id)   REFERENCES orders(order_id),
  CONSTRAINT fk_items_product FOREIGN KEY (product_id) REFERENCES products(product_id),
  CONSTRAINT fk_items_seller  FOREIGN KEY (seller_id)  REFERENCES sellers(seller_id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 6. shipments  (91,994 rows expected)
-- Invariant: one shipment per order (UNIQUE on order_id).
-- ----------------------------------------------------------------------------
CREATE TABLE shipments (
  shipment_id      VARCHAR(12)  NOT NULL,
  order_id         VARCHAR(12)  NOT NULL,
  carrier          ENUM('BlueDart','Delhivery','Ekart','InHouse') NOT NULL,
  shipped_at       DATETIME     NOT NULL,
  delivered_at     DATETIME     NULL,
  ship_from_city   VARCHAR(50)  NOT NULL,
  ship_to_city     VARCHAR(50)  NOT NULL,
  shipping_cost    DECIMAL(8,2) NOT NULL,
  delivery_status  ENUM('OnTime','Late_1_2d','Late_3_5d','Late_5p','Lost','InTransit') NOT NULL,
  PRIMARY KEY (shipment_id),
  UNIQUE KEY uq_shipments_order (order_id),
  KEY idx_shipments_carrier   (carrier),
  KEY idx_shipments_to_city   (ship_to_city),
  KEY idx_shipments_status    (delivery_status),
  CONSTRAINT fk_shipments_order
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- Verification — should return 6 rows, all with table_rows = 0
-- ----------------------------------------------------------------------------
SELECT table_name, table_rows
FROM information_schema.tables
WHERE table_schema = 'quickkart'
ORDER BY table_name;



--------------------------DATA-LOADDING----------------------------------------------------
USE quickkart;
SET GLOBAL local_infile = 1;
SET FOREIGN_KEY_CHECKS = 0;
SET UNIQUE_CHECKS     = 0;

TRUNCATE TABLE customers;
LOAD DATA LOCAL INFILE 'C:/Users/Dell/Desktop/quick_kart/raw-data/customers.csv'
INTO TABLE customers
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, signup_date, city, state, segment);

TRUNCATE TABLE sellers;
LOAD DATA LOCAL INFILE 'C:/Users/Dell/Desktop/quick_kart/raw-data/sellers.csv'
INTO TABLE sellers
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(seller_id, seller_name, primary_city, rating);

TRUNCATE TABLE products;
LOAD DATA LOCAL INFILE 'C:/Users/Dell/Desktop/quick_kart/raw-data/products.csv'
INTO TABLE products
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(product_id, category, subcategory, base_price);

TRUNCATE TABLE orders;
LOAD DATA LOCAL INFILE 'C:/Users/Dell/Desktop/quick_kart/raw-data/orders.csv'
INTO TABLE orders
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(order_id, customer_id, created_at, status, payment_method,
 promised_delivery_date, @b)
SET is_fast_delivery_eligible = CASE WHEN @b IN ('True','true','1') THEN 1 ELSE 0 END;

TRUNCATE TABLE order_items;
LOAD DATA LOCAL INFILE 'C:/Users/Dell/Desktop/quick_kart/raw-data/order_items.csv'
INTO TABLE order_items
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(order_item_id, order_id, product_id, seller_id, quantity,
 unit_price, discount_pct, platform_fee_pct);

TRUNCATE TABLE shipments;
LOAD DATA LOCAL INFILE 'C:/Users/Dell/Desktop/quick_kart/raw-data/shipments.csv'
INTO TABLE shipments
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(shipment_id, order_id, carrier, shipped_at, @d,
 ship_from_city, ship_to_city, shipping_cost, delivery_status)
SET delivered_at = NULLIF(@d, '');

SET FOREIGN_KEY_CHECKS = 1;
SET UNIQUE_CHECKS     = 1;



---------------------------------------------------------------------------------------------------
-- ============================================================================
-- QuickKart Analytics — 03_profile.sql
-- 8 data-quality and profiling checks. Run AFTER 02_load_data_READY.sql.
-- Each query returns expected values in its header comment for verification.
-- ============================================================================

USE quickkart;

-- ----------------------------------------------------------------------------
-- 1. Row counts (sanity recheck)
--    Expected: 25000 / 400 / 3000 / 100000 / 169929 / 91994
-- ----------------------------------------------------------------------------
SELECT 'customers'   AS tbl, COUNT(*) AS n FROM customers
UNION ALL SELECT 'sellers',     COUNT(*) FROM sellers
UNION ALL SELECT 'products',    COUNT(*) FROM products
UNION ALL SELECT 'orders',      COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'shipments',   COUNT(*) FROM shipments;

-- ----------------------------------------------------------------------------
-- 2. Order status distribution
--    Expected: Delivered ~82069, Shipped ~5043, Cancelled + Returned the rest
-- ----------------------------------------------------------------------------
SELECT status, COUNT(*) AS n,
       ROUND(100.0 * COUNT(*) / (SELECT COUNT(*) FROM orders), 2) AS pct
FROM orders
GROUP BY status
ORDER BY n DESC;

-- ----------------------------------------------------------------------------
-- 3. Date range coverage (should span ~18 months: 2024-07 to 2025-12)
-- ----------------------------------------------------------------------------
SELECT MIN(created_at) AS first_order,
       MAX(created_at) AS last_order,
       TIMESTAMPDIFF(MONTH, MIN(created_at), MAX(created_at)) AS months_span
FROM orders;

-- ----------------------------------------------------------------------------
-- 4. Shipments 1:1 invariant — every shipment maps to a unique order
--    Expected: zero rows (no duplicates)
-- ----------------------------------------------------------------------------
SELECT order_id, COUNT(*) AS dup_count
FROM shipments
GROUP BY order_id
HAVING COUNT(*) > 1;

-- ----------------------------------------------------------------------------
-- 5. Referential integrity: orphan order_items (items pointing at missing orders)
--    Expected: zero rows
-- ----------------------------------------------------------------------------
SELECT oi.order_id, COUNT(*) AS orphan_items
FROM order_items oi
LEFT JOIN orders o ON o.order_id = oi.order_id
WHERE o.order_id IS NULL
GROUP BY oi.order_id;

-- ----------------------------------------------------------------------------
-- 6. delivery_status × order.status crosstab
--    Sanity: Delivered orders should mostly have OnTime / Late_* shipments.
--    Cancelled orders should have NO shipment row at all.
-- ----------------------------------------------------------------------------
SELECT o.status, s.delivery_status, COUNT(*) AS n
FROM orders o
LEFT JOIN shipments s ON s.order_id = o.order_id
GROUP BY o.status, s.delivery_status
ORDER BY o.status, n DESC;

-- ----------------------------------------------------------------------------
-- 7. BUGGY DEMO — DATEDIFF gotcha for the class
--    Question: how many delivered orders had delivered_at > promised_delivery_date?
--    This BUGGY version uses DATEDIFF(delivered_at, promised_delivery_date) > 0
--    which TRUNCATES the time portion. A delivery at 23:59 on the promised day
--    will register as ON-TIME here, but MySQL's > comparison would say it's late.
--    Teach the difference. The CORRECT computation is in 04_view_order_facts.sql.
-- ----------------------------------------------------------------------------
SELECT
  -- BUGGY: date-only diff, misses intraday "late" deliveries
  SUM(CASE WHEN DATEDIFF(s.delivered_at, o.promised_delivery_date) > 0 THEN 1 ELSE 0 END) AS buggy_datediff_count,
  -- CORRECT: full timestamp comparison
  SUM(CASE WHEN s.delivered_at > o.promised_delivery_date THEN 1 ELSE 0 END) AS correct_ts_count,
  COUNT(*) AS total_delivered
FROM orders o
JOIN shipments s ON s.order_id = o.order_id
WHERE o.status = 'Delivered';

-- ----------------------------------------------------------------------------
-- 8. GMV by order status — only Delivered counts toward "real" GMV
--    Expected for Delivered: 2,784,007,580.00
-- ----------------------------------------------------------------------------
SELECT o.status,
       COUNT(DISTINCT o.order_id)             AS orders_n,
       ROUND(SUM(oi.quantity * oi.unit_price), 2) AS gmv_inr
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.status
ORDER BY gmv_inr DESC;


-------------------------analytical view at order_item level------------------------------------------------------------
-- ============================================================================
-- QuickKart Analytics — 04_view_order_facts.sql
-- Creates v_order_facts: denormalized analytical view at order_item grain.
-- Filtered to Delivered orders only (this is the analytical universe).
-- Run AFTER 03_profile.sql.
-- ============================================================================

USE quickkart;

DROP VIEW IF EXISTS v_order_facts;

CREATE VIEW v_order_facts AS
SELECT
  -- order keys / dates
  o.order_id,
  o.customer_id,
  o.created_at,
  DATE_FORMAT(o.created_at, '%Y-%m')        AS order_month,
  o.promised_delivery_date,
  o.payment_method,
  o.is_fast_delivery_eligible,

  -- customer attrs
  c.city                                    AS customer_city,
  c.state                                   AS customer_state,
  c.segment                                 AS customer_segment,

  -- item / product / seller
  oi.order_item_id,
  oi.product_id,
  p.category,
  p.subcategory,
  oi.seller_id,
  s.seller_name,
  s.primary_city                            AS seller_city,
  s.rating                                  AS seller_rating,
  oi.quantity,
  oi.unit_price,
  oi.discount_pct,
  oi.platform_fee_pct,

  -- revenue measures
  (oi.quantity * oi.unit_price)                                     AS line_revenue_gross,
  (oi.quantity * oi.unit_price * (1 - oi.discount_pct))             AS line_revenue_net,
  (oi.quantity * oi.unit_price * (1 - oi.discount_pct)
                              * oi.platform_fee_pct)                AS platform_fee,

  -- shipment attrs
  sh.carrier,
  sh.shipped_at,
  sh.delivered_at,
  sh.ship_from_city,
  sh.ship_to_city,
  sh.shipping_cost,
  sh.delivery_status,

  -- DERIVED: the canonical "is_delayed" flag, full timestamp comparison
  CASE WHEN sh.delivered_at > o.promised_delivery_date THEN 1 ELSE 0 END AS is_delayed,

  -- DERIVED: delivery lag in days (NULL if not delivered)
  TIMESTAMPDIFF(HOUR, o.created_at, sh.delivered_at) / 24.0          AS delivery_lag_days

FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
JOIN customers   c  ON c.customer_id = o.customer_id
JOIN products    p  ON p.product_id = oi.product_id
JOIN sellers     s  ON s.seller_id = oi.seller_id
LEFT JOIN shipments sh ON sh.order_id = o.order_id
WHERE o.status = 'Delivered';

-- ============================================================================
-- VERIFICATION
-- ============================================================================

-- Row count — must equal 139,394
SELECT COUNT(*) AS view_rows_expect_139394 FROM v_order_facts;

-- Distinct orders — must equal 82,069
SELECT COUNT(DISTINCT order_id) AS orders_expect_82069 FROM v_order_facts;

-- GMV — must equal 2,784,007,580.00
SELECT ROUND(SUM(line_revenue_gross), 2) AS gmv_expect_2784007580 FROM v_order_facts;

-- Overall delayed rate at order grain — should be ~24.92%
SELECT
  ROUND(100.0 * SUM(is_delayed) / COUNT(*), 2) AS pct_items_delayed,
  ROUND(100.0 * COUNT(DISTINCT CASE WHEN is_delayed = 1 THEN order_id END)
              / COUNT(DISTINCT order_id), 2)    AS pct_orders_delayed
FROM v_order_facts;

---------------------------Business questions-------------------------------------------------------------
-- ============================================================================
-- QuickKart Analytics — 05_queries.sql
-- Brief Section B answers: B1 (monthly metrics), B2 (delay → repeat),
-- B3 (seller-carrier-city performance), plus lane analysis.
-- Run AFTER 04_view_order_facts.sql.
-- ============================================================================

USE quickkart;

-- ============================================================================
-- B1 — Monthly Marketplace Metrics
-- Per (month, customer_city): GMV, n_orders, n_customers, repeat_purchase_rate.
-- Expected: 216 rows (18 months × 12 cities)
-- ============================================================================

WITH monthly AS (
  SELECT
    order_month,
    customer_city                           AS city,
    SUM(line_revenue_gross)                 AS gmv,
    COUNT(DISTINCT order_id)                AS number_of_orders,
    COUNT(DISTINCT customer_id)             AS unique_customers
  FROM v_order_facts
  GROUP BY order_month, customer_city
),
-- For each (month, city): how many customers had >= 2 delivered orders UP TO that month?
cust_running AS (
  SELECT
    f.order_month,
    f.customer_city                         AS city,
    f.customer_id,
    COUNT(DISTINCT f2.order_id)             AS cum_orders
  FROM v_order_facts f
  JOIN v_order_facts f2
    ON f2.customer_id = f.customer_id
   AND f2.customer_city = f.customer_city
   AND f2.order_month <= f.order_month
  GROUP BY f.order_month, f.customer_city, f.customer_id
),
repeat_counts AS (
  SELECT order_month, city,
         COUNT(DISTINCT CASE WHEN cum_orders >= 2 THEN customer_id END) AS repeat_customers
  FROM cust_running
  GROUP BY order_month, city
)
SELECT m.order_month                                   AS month,
       m.city,
       ROUND(m.gmv, 2)                                 AS gmv_inr,
       m.number_of_orders,
       m.unique_customers,
       ROUND(100.0 * COALESCE(r.repeat_customers, 0) / NULLIF(m.unique_customers, 0), 2)
                                                       AS repeat_purchase_rate_pct
FROM monthly m
LEFT JOIN repeat_counts r ON r.order_month = m.order_month AND r.city = m.city
ORDER BY m.order_month, m.city;

-- ============================================================================
-- B2 — Impact of First-Order Delay on Repeat
-- For each customer, classify their FIRST delivered order as OnTime/Delayed,
-- then compute the share who placed >= 1 more delivered order within 90 days.
-- Expected: OnTime ~40.18%, Delayed ~39.28% (the ~0.9pp contrarian headline)
-- ============================================================================

WITH order_grain AS (
  -- One row per delivered order (collapse v_order_facts from item to order grain)
  SELECT DISTINCT order_id, customer_id, delivered_at, is_delayed
  FROM v_order_facts
),
first_order AS (
  SELECT customer_id,
         MIN(delivered_at) AS first_delivered_at
  FROM order_grain
  GROUP BY customer_id
),
first_with_flag AS (
  SELECT og.customer_id,
         og.delivered_at AS first_delivered_at,
         og.is_delayed   AS first_was_delayed
  FROM order_grain og
  JOIN first_order fo
    ON fo.customer_id = og.customer_id
   AND fo.first_delivered_at = og.delivered_at
),
repeats_90d AS (
  SELECT f.customer_id,
         MAX(CASE
               WHEN og.delivered_at > f.first_delivered_at
                AND og.delivered_at <= f.first_delivered_at + INTERVAL 90 DAY
               THEN 1 ELSE 0 END) AS repeated_within_90d
  FROM first_with_flag f
  LEFT JOIN order_grain og ON og.customer_id = f.customer_id
  GROUP BY f.customer_id
)
SELECT
  CASE WHEN f.first_was_delayed = 1 THEN 'Delayed' ELSE 'OnTime' END AS first_order_delay_status,
  COUNT(*)                                                            AS customers,
  SUM(r.repeated_within_90d)                                          AS repeated_n,
  ROUND(100.0 * SUM(r.repeated_within_90d) / COUNT(*), 2)             AS repeat_90d_rate_pct
FROM first_with_flag f
JOIN repeats_90d   r ON r.customer_id = f.customer_id
GROUP BY first_order_delay_status
ORDER BY first_order_delay_status;

-- ============================================================================
-- B3 PRECHECK — distribution of (seller, carrier, city) combo sizes
-- Brief says ">= 30 delivered orders" but actual max is 26. Use 20 instead.
-- Teaching moment: adapt the spec to the data.
-- ============================================================================
WITH combos AS (
  SELECT seller_id, carrier, ship_to_city,
         COUNT(DISTINCT order_id) AS n_orders
  FROM v_order_facts
  GROUP BY seller_id, carrier, ship_to_city
)
SELECT
  SUM(CASE WHEN n_orders >= 10 THEN 1 ELSE 0 END) AS combos_ge_10,
  SUM(CASE WHEN n_orders >= 15 THEN 1 ELSE 0 END) AS combos_ge_15,
  SUM(CASE WHEN n_orders >= 20 THEN 1 ELSE 0 END) AS combos_ge_20,
  SUM(CASE WHEN n_orders >= 25 THEN 1 ELSE 0 END) AS combos_ge_25,
  SUM(CASE WHEN n_orders >= 30 THEN 1 ELSE 0 END) AS combos_ge_30,
  MAX(n_orders) AS max_orders_in_any_combo
FROM combos;

-- ============================================================================
-- B3 — Seller–Carrier–City Performance (threshold ADAPTED: >= 20)
-- Expected: ~21 rows
-- ============================================================================
WITH ord_grain AS (
  SELECT DISTINCT order_id, seller_id, carrier, ship_to_city,
         is_delayed,
         line_revenue_gross_at_order
  FROM (
    SELECT order_id, seller_id, carrier, ship_to_city, is_delayed,
           SUM(line_revenue_gross) OVER (PARTITION BY order_id, seller_id) AS line_revenue_gross_at_order
    FROM v_order_facts
  ) x
),
delay_days AS (
  SELECT order_id,
         GREATEST(DATEDIFF(MAX(delivered_at), MAX(promised_delivery_date)), 0) AS days_late
  FROM v_order_facts
  WHERE is_delayed = 1
  GROUP BY order_id
)
SELECT
  v.seller_id,
  v.carrier,
  v.ship_to_city,
  COUNT(DISTINCT v.order_id)                                AS n_orders,
  ROUND(SUM(v.line_revenue_gross), 2)                       AS total_gmv,
  ROUND(SUM(CASE WHEN v.is_delayed = 1 THEN v.line_revenue_gross ELSE 0 END), 2) AS delayed_gmv,
  ROUND(100.0 * COUNT(DISTINCT CASE WHEN v.is_delayed = 1 THEN v.order_id END)
              / COUNT(DISTINCT v.order_id), 2)              AS delayed_order_rate_pct,
  ROUND(AVG(dd.days_late), 2)                               AS avg_delay_days_for_late
FROM v_order_facts v
LEFT JOIN delay_days dd ON dd.order_id = v.order_id
GROUP BY v.seller_id, v.carrier, v.ship_to_city
HAVING COUNT(DISTINCT v.order_id) >= 20
ORDER BY delayed_order_rate_pct DESC, total_gmv DESC;

-- ============================================================================
-- B3 EXTRA — Carrier-level delay rate (the InHouse vs externals story)
-- Expected: Delhivery ~32.29 / Ekart ~31.32 / BlueDart ~26.01 / InHouse ~5.09
-- ============================================================================
SELECT carrier,
       COUNT(DISTINCT order_id) AS n_orders,
       ROUND(100.0 * COUNT(DISTINCT CASE WHEN is_delayed = 1 THEN order_id END)
                   / COUNT(DISTINCT order_id), 2) AS delayed_pct
FROM v_order_facts
GROUP BY carrier
ORDER BY delayed_pct DESC;

-- ============================================================================
-- LANE ANALYSIS — Top 10 worst (ship_from -> ship_to) lanes with n_orders >= 100
-- Expected: all 10 terminate in Lucknow or Jaipur with 51-58% delay rates
-- ============================================================================
SELECT
  ship_from_city,
  ship_to_city,
  COUNT(DISTINCT order_id) AS n_orders,
  ROUND(100.0 * COUNT(DISTINCT CASE WHEN is_delayed = 1 THEN order_id END)
              / COUNT(DISTINCT order_id), 2) AS delayed_pct
FROM v_order_facts
GROUP BY ship_from_city, ship_to_city
HAVING COUNT(DISTINCT order_id) >= 100
ORDER BY delayed_pct DESC
LIMIT 10;


----------------------------B4 optimization-------------------------------------------------------------
-- ============================================================================
-- QuickKart Analytics — 06_b4_optimization.sql
-- B4: Query Optimization. Rewrite the naive correlated-subquery query as a
-- JOIN, then add a supporting composite index. Compare runtimes via EXPLAIN.
-- Expected: both versions return 28,312 rows (output-equivalent).
-- ============================================================================

USE quickkart;

-- ============================================================================
-- (a) ORIGINAL — the naive query from the brief
-- - Correlated subquery in SELECT (one execution per outer row)
-- - EXISTS correlated subquery in WHERE (another execution per outer row)
-- Both lookups hit shipments.order_id; on 100K orders that's 200K probes.
-- ============================================================================
EXPLAIN
SELECT o.order_id,
       (SELECT delivered_at
        FROM shipments s
        WHERE s.order_id = o.order_id) AS delivered_at,
       o.created_at,
       c.city
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE EXISTS (
  SELECT 1
  FROM shipments s2
  WHERE s2.order_id = o.order_id
    AND s2.delivery_status <> 'OnTime'
);

-- Run it (count first to confirm output-equivalence with the rewrite)
SELECT COUNT(*) AS original_row_count_expect_28312
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE EXISTS (
  SELECT 1 FROM shipments s2
  WHERE s2.order_id = o.order_id
    AND s2.delivery_status <> 'OnTime'
);

-- ============================================================================
-- (a) REWRITE — single INNER JOIN to shipments, filter pushed into ON-clause
-- - One pass over shipments (filtered) instead of two correlated subqueries
-- - The optimizer can use a single index scan on shipments(order_id)
-- ============================================================================
EXPLAIN
SELECT o.order_id,
       s.delivered_at,
       o.created_at,
       c.city
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN shipments s ON s.order_id   = o.order_id
                AND s.delivery_status <> 'OnTime';

SELECT COUNT(*) AS rewrite_row_count_expect_28312
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN shipments s ON s.order_id   = o.order_id
                AND s.delivery_status <> 'OnTime';

-- ============================================================================
-- (c) SUPPORTING INDEX — composite (delivery_status, order_id) on shipments
-- Lets the optimizer filter Late_* shipments first (selective ~30%),
-- then join back to orders.order_id without a full table scan.
-- ============================================================================
CREATE INDEX idx_shipments_status_order
  ON shipments (delivery_status, order_id);

-- Re-run EXPLAIN with the new index — expect:
--   - "ref" / "range" access on shipments instead of ALL
--   - "Using index" in the Extra column (covering)
EXPLAIN
SELECT o.order_id,
       s.delivered_at,
       o.created_at,
       c.city
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
JOIN shipments s ON s.order_id   = o.order_id
                AND s.delivery_status <> 'OnTime';

-- ============================================================================
-- (b) Why the rewrite is faster — talking points for the live interview
--
--  1) Correlated subqueries in MySQL are re-executed for each outer row.
--     Two correlated subqueries (SELECT-list + EXISTS) means ~2 × 100K probes.
--  2) The JOIN rewrite produces ONE driver scan of shipments filtered by
--     delivery_status, then a hash/index join back to orders.
--  3) The new composite index (delivery_status, order_id) is COVERING for the
--     join predicate -- MySQL can serve the lookup from the index without
--     touching the data pages.
--  4) Output is identical: both forms return exactly the rows where at least
--     one shipment exists for the order AND that shipment is not OnTime.
--     The naive form pulls delivered_at via subquery; the rewrite gets it
--     "for free" from the JOIN, eliminating the second correlated lookup.
-- ============================================================================
