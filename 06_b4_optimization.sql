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
