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
