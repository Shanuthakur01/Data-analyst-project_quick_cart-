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
