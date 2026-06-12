-- ============================================================================
-- QuickKart Analytics — 02_load_data_READY.sql
-- Loads the 6 CSVs into the quickkart database.
-- Paths hardcoded for: C:/Users/Hp/Desktop/quick_cart/raw-data/
-- Run AFTER 01_schema.sql. Execute the whole file (Ctrl+Shift+Enter).
-- ============================================================================

USE quickkart;

-- Disable FK checks during load so we can load tables in any order
-- and avoid spurious failures from forward references.
SET FOREIGN_KEY_CHECKS = 0;
SET UNIQUE_CHECKS     = 0;

-- ----------------------------------------------------------------------------
-- 1. customers   (expected 25,000)
-- ----------------------------------------------------------------------------
TRUNCATE TABLE customers;
LOAD DATA LOCAL INFILE 'C:/Users/Hp/Desktop/quick_cart/raw-data/customers.csv'
INTO TABLE customers
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(customer_id, signup_date, city, state, segment);

-- ----------------------------------------------------------------------------
-- 2. sellers     (expected 400)
-- ----------------------------------------------------------------------------
TRUNCATE TABLE sellers;
LOAD DATA LOCAL INFILE 'C:/Users/Hp/Desktop/quick_cart/raw-data/sellers.csv'
INTO TABLE sellers
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(seller_id, seller_name, primary_city, rating);

-- ----------------------------------------------------------------------------
-- 3. products    (expected 3,000)
-- ----------------------------------------------------------------------------
TRUNCATE TABLE products;
LOAD DATA LOCAL INFILE 'C:/Users/Hp/Desktop/quick_cart/raw-data/products.csv'
INTO TABLE products
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(product_id, category, subcategory, base_price);

-- ----------------------------------------------------------------------------
-- 4. orders      (expected 100,000)
-- The boolean 'is_fast_delivery_eligible' arrives as 'True'/'False' in the CSV.
-- We stage it into @b and cast to 1/0 on the way in.
-- ----------------------------------------------------------------------------
TRUNCATE TABLE orders;
LOAD DATA LOCAL INFILE 'C:/Users/Hp/Desktop/quick_cart/raw-data/orders.csv'
INTO TABLE orders
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(order_id, customer_id, created_at, status, payment_method,
 promised_delivery_date, @b)
SET is_fast_delivery_eligible = CASE WHEN @b IN ('True','true','1') THEN 1 ELSE 0 END;

-- ----------------------------------------------------------------------------
-- 5. order_items (expected 169,929)
-- ----------------------------------------------------------------------------
TRUNCATE TABLE order_items;
LOAD DATA LOCAL INFILE 'C:/Users/Hp/Desktop/quick_cart/raw-data/order_items.csv'
INTO TABLE order_items
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(order_item_id, order_id, product_id, seller_id, quantity,
 unit_price, discount_pct, platform_fee_pct);

-- ----------------------------------------------------------------------------
-- 6. shipments   (expected 91,994)
-- delivered_at can be empty in the CSV (Lost/InTransit shipments).
-- Stage into @d and convert '' -> NULL.
-- ----------------------------------------------------------------------------
TRUNCATE TABLE shipments;
LOAD DATA LOCAL INFILE 'C:/Users/Hp/Desktop/quick_cart/raw-data/shipments.csv'
INTO TABLE shipments
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
LINES TERMINATED BY '\n'
IGNORE 1 LINES
(shipment_id, order_id, carrier, shipped_at, @d,
 ship_from_city, ship_to_city, shipping_cost, delivery_status)
SET delivered_at = NULLIF(@d, '');

-- Re-enable checks
SET FOREIGN_KEY_CHECKS = 1;
SET UNIQUE_CHECKS     = 1;

-- ============================================================================
-- VERIFICATION — these three SELECTs MUST match the expected values below.
-- ============================================================================

-- Row counts
SELECT 'customers'   AS tbl, COUNT(*) AS loaded, 25000  AS expected FROM customers
UNION ALL SELECT 'sellers',     COUNT(*), 400    FROM sellers
UNION ALL SELECT 'products',    COUNT(*), 3000   FROM products
UNION ALL SELECT 'orders',      COUNT(*), 100000 FROM orders
UNION ALL SELECT 'order_items', COUNT(*), 169929 FROM order_items
UNION ALL SELECT 'shipments',   COUNT(*), 91994  FROM shipments;

-- GMV checksum — must equal 2784007580.00 (₹278.40 crore) to the rupee
SELECT ROUND(SUM(oi.quantity * oi.unit_price), 2) AS gmv_inr_expect_2784007580
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
WHERE o.status = 'Delivered';

-- Cohort checksums — must equal 82069 delivered orders, 23227 unique buyers
SELECT
  COUNT(DISTINCT order_id)    AS delivered_orders_expect_82069,
  COUNT(DISTINCT customer_id) AS unique_buyers_expect_23227
FROM orders WHERE status = 'Delivered';
