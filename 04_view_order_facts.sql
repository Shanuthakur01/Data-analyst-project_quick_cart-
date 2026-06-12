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
