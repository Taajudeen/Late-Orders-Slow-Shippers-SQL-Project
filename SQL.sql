USE northwind;

-- ============================================================
-- 0. DATABASE AND TABLE VALIDATION
-- ============================================================
SHOW TABLES;
SHOW COLUMNS FROM orders;
SHOW COLUMNS FROM order_details;
SHOW COLUMNS FROM products;
SHOW COLUMNS FROM employees;
SHOW COLUMNS FROM customers;
SHOW COLUMNS FROM shippers;
SHOW COLUMNS FROM inventory_transactions;
SHOW COLUMNS FROM inventory_transaction_types;

-- ============================================================
-- 1. MONTHLY ORDER COUNT AND ORDER VALUE (CORE Q1)
-- Order value = unit_price * quantity * (1 - discount)
-- Freight/shipping_fee is not joined into detail-level calculations.
-- ============================================================
SELECT
    DATE_FORMAT(o.order_date, '%Y-%m') AS order_month,
    COUNT(DISTINCT o.id) AS total_orders,
    ROUND(SUM(od.unit_price * od.quantity * (1 - od.discount)), 2)
        AS total_order_value
FROM orders o
JOIN order_details od ON od.order_id = o.id
GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
ORDER BY order_month;

-- ============================================================
-- 2. SHIPPING STATUS AND ELAPSED SHIPPING DAYS (CORE Q2 SUBSTITUTE)
-- Exact late/on-time status is unavailable because required_date is absent.
-- ============================================================
SELECT
    COUNT(*) AS total_orders,
    SUM(shipped_date IS NOT NULL) AS shipped_orders,
    SUM(shipped_date IS NULL) AS unshipped_orders,
    ROUND(
        100.0 * SUM(shipped_date IS NOT NULL) / NULLIF(COUNT(*), 0), 2
    ) AS shipped_percentage,
    ROUND(AVG(CASE WHEN shipped_date IS NOT NULL
        THEN DATEDIFF(shipped_date, order_date) END), 2) AS avg_days_to_ship
FROM orders;

-- Exact late-order query required by brief, shown for documentation only.
-- It cannot execute against this schema because required_date does not exist.
-- SELECT id, order_date, required_date, shipped_date
-- FROM orders
-- WHERE shipped_date > required_date;

-- ============================================================
-- 3. SHIPPER PERFORMANCE (CORE Q3 SUBSTITUTE)
-- ============================================================
SELECT
    COALESCE(s.company, 'Unassigned shipper') AS shipper_name,
    COUNT(o.id) AS total_orders,
    SUM(o.id IS NOT NULL AND o.shipped_date IS NOT NULL) AS shipped_orders,
    SUM(o.id IS NOT NULL AND o.shipped_date IS NULL) AS unshipped_orders,
    ROUND(AVG(CASE WHEN o.shipped_date IS NOT NULL
        THEN DATEDIFF(o.shipped_date, o.order_date) END), 2)
        AS avg_days_to_ship,
    ROUND(AVG(o.shipping_fee), 2) AS avg_shipping_fee
FROM orders o
LEFT JOIN shippers s ON s.id = o.shipper_id
GROUP BY s.id, s.company
ORDER BY total_orders DESC;

-- ============================================================
-- 4. COUNTRY-WISE SHIPPING FEE (CORE Q4)
-- ============================================================
SELECT
    COALESCE(ship_country_region, 'Unknown') AS country,
    COUNT(*) AS total_orders,
    ROUND(SUM(shipping_fee), 2) AS total_shipping_fee,
    ROUND(AVG(shipping_fee), 2) AS avg_shipping_fee
FROM orders
GROUP BY ship_country_region
ORDER BY total_shipping_fee DESC;

-- ============================================================
-- 5. EMPLOYEE ORDER / SHIPPING PERFORMANCE (STANDARD Q5)
-- Correct NULL handling: a LEFT JOIN's unmatched row must not be
-- counted as an unshipped order.
-- ============================================================
SELECT
    e.id AS employee_id,
    CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
    COUNT(o.id) AS total_orders,
    SUM(o.id IS NOT NULL AND o.shipped_date IS NOT NULL) AS shipped_orders,
    SUM(o.id IS NOT NULL AND o.shipped_date IS NULL) AS unshipped_orders,
    ROUND(AVG(CASE WHEN o.shipped_date IS NOT NULL
        THEN DATEDIFF(o.shipped_date, o.order_date) END), 2)
        AS avg_days_to_ship
FROM employees e
LEFT JOIN orders o ON o.employee_id = e.id
GROUP BY e.id, e.first_name, e.last_name
ORDER BY total_orders DESC, employee_name;

-- ============================================================
-- 6. PRODUCT INVENTORY MOVEMENT / REORDER REVIEW (STANDARD Q6)
-- Purchases are positive; sold and waste are negative.
-- On Hold is excluded pending confirmation of the business rule.
-- This is NOT a true current stock balance without opening stock.
-- ============================================================
SELECT
    p.id AS product_id,
    p.product_name,
    p.category,
    p.reorder_level,
    COALESCE(SUM(CASE
        WHEN it.transaction_type = 1 THEN it.quantity
        WHEN it.transaction_type IN (2, 4) THEN -it.quantity
        ELSE 0
    END), 0) AS estimated_net_movement,
    CASE
        WHEN COALESCE(SUM(CASE
            WHEN it.transaction_type = 1 THEN it.quantity
            WHEN it.transaction_type IN (2, 4) THEN -it.quantity
            ELSE 0
        END), 0) < COALESCE(p.reorder_level, 0)
        THEN 'Movement below reorder threshold - investigate'
        ELSE 'Movement at/above reorder threshold'
    END AS movement_review
FROM products p
LEFT JOIN inventory_transactions it ON it.product_id = p.id
WHERE p.discontinued = 0
GROUP BY p.id, p.product_name, p.category, p.reorder_level
ORDER BY estimated_net_movement ASC;

-- Transaction type totals
SELECT
    itt.type_name,
    COUNT(it.id) AS transaction_count,
    COALESCE(SUM(it.quantity), 0) AS total_quantity
FROM inventory_transaction_types itt
LEFT JOIN inventory_transactions it ON it.transaction_type = itt.id
GROUP BY itt.id, itt.type_name
ORDER BY itt.id;

-- ============================================================
-- 7. CUSTOMER ORDER VALUE AND ABOVE-AVERAGE CUSTOMERS (STANDARD Q7)
-- First aggregate order value per customer, then compare each customer
-- total to the average customer total.
-- ============================================================
WITH customer_totals AS (
    SELECT
        c.id AS customer_id,
        c.company AS customer_name,
        c.country_region,
        COUNT(DISTINCT o.id) AS total_orders,
        SUM(od.unit_price * od.quantity * (1 - od.discount)) AS total_value
    FROM customers c
    JOIN orders o ON o.customer_id = c.id
    JOIN order_details od ON od.order_id = o.id
    GROUP BY c.id, c.company, c.country_region
)
SELECT
    customer_id,
    customer_name,
    country_region,
    total_orders,
    ROUND(total_value, 2) AS total_order_value,
    ROUND(total_value / NULLIF(total_orders, 0), 2) AS avg_value_per_order
FROM customer_totals
WHERE total_value > (SELECT AVG(total_value) FROM customer_totals)
ORDER BY total_value DESC;

-- Full customer ranking
SELECT
    c.id AS customer_id,
    c.company AS customer_name,
    c.country_region,
    COUNT(DISTINCT o.id) AS total_orders,
    ROUND(SUM(od.unit_price * od.quantity * (1 - od.discount)), 2)
        AS total_order_value,
    ROUND(
        SUM(od.unit_price * od.quantity * (1 - od.discount))
        / NULLIF(COUNT(DISTINCT o.id), 0), 2
    ) AS average_order_value
FROM customers c
JOIN orders o ON o.customer_id = c.id
JOIN order_details od ON od.order_id = o.id
GROUP BY c.id, c.company, c.country_region
ORDER BY total_order_value DESC;

-- ============================================================
-- 8. CATEGORY SALES PERFORMANCE (ADVANCED Q8 SUBSTITUTE)
-- Category late-rate ranking cannot be calculated without required_date.
-- ============================================================
SELECT
    p.category,
    COUNT(DISTINCT o.id) AS orders_containing_category,
    SUM(od.quantity) AS units_sold,
    ROUND(SUM(od.unit_price * od.quantity * (1 - od.discount)), 2)
        AS category_sales_value
FROM products p
JOIN order_details od ON od.product_id = p.id
JOIN orders o ON o.id = od.order_id
GROUP BY p.category
ORDER BY category_sales_value DESC;

-- ============================================================
-- 9. UNSHIPPED ORDERS (ADVANCED Q9 SUBSTITUTE)
-- These are unshipped orders, not necessarily overdue orders.
-- ============================================================
SELECT
    o.id AS order_id,
    o.order_date,
    o.customer_id,
    c.company AS customer_name,
    o.employee_id,
    o.shipper_id,
    o.shipping_fee,
    DATEDIFF(CURDATE(), DATE(o.order_date)) AS age_days_since_order
FROM orders o
LEFT JOIN customers c ON c.id = o.customer_id
WHERE o.shipped_date IS NULL
ORDER BY o.order_date;

-- ============================================================
-- 10. SLA TARGET TABLE
-- Structure only. Populate target_days only with approved targets
-- supplied by the assignment/instructor/business. No arbitrary SLA
-- thresholds are inserted by this project.
-- ============================================================
CREATE TABLE IF NOT EXISTS sla_targets (
    shipper_id INT NOT NULL PRIMARY KEY,
    target_days DECIMAL(5,2) NOT NULL,
    target_source VARCHAR(255) NOT NULL,
    CONSTRAINT fk_sla_targets_shipper
        FOREIGN KEY (shipper_id) REFERENCES shippers(id)
);

-- Add approved SLA rows only after receiving target values.
-- Example format (do not execute with invented values):
-- INSERT INTO sla_targets (shipper_id, target_days, target_source)
-- VALUES (1, <approved_days>, 'Assignment/instructor-approved target');

-- SLA comparison can be run after approved targets have been entered.
SELECT
    s.id AS shipper_id,
    s.company AS shipper_name,
    st.target_days,
    ROUND(AVG(CASE WHEN o.shipped_date IS NOT NULL
        THEN DATEDIFF(o.shipped_date, o.order_date) END), 2)
        AS actual_avg_days_to_ship,
    CASE
        WHEN st.target_days IS NULL THEN 'Target not configured'
        WHEN AVG(CASE WHEN o.shipped_date IS NOT NULL
            THEN DATEDIFF(o.shipped_date, o.order_date) END) <= st.target_days
            THEN 'Within configured duration target'
        ELSE 'Above configured duration target'
    END AS duration_target_result
FROM shippers s
LEFT JOIN sla_targets st ON st.shipper_id = s.id
LEFT JOIN orders o ON o.shipper_id = s.id
GROUP BY s.id, s.company, st.target_days
ORDER BY s.id;

-- ============================================================
-- 11. VIEW: ORDER FULFILMENT
-- Shipping duration is elapsed days; no late/on-time label is assigned.
-- ============================================================
CREATE OR REPLACE VIEW v_order_fulfilment AS
SELECT
    o.id AS order_id,
    o.order_date,
    o.shipped_date,
    o.customer_id,
    c.company AS customer_name,
    o.employee_id,
    CONCAT(e.first_name, ' ', e.last_name) AS employee_name,
    o.shipper_id,
    s.company AS shipper_name,
    o.ship_country_region,
    o.shipping_fee,
    DATEDIFF(o.shipped_date, o.order_date) AS days_to_ship,
    CASE WHEN o.shipped_date IS NULL
        THEN 'Unshipped' ELSE 'Shipped' END AS shipping_status,
    COALESCE(ov.order_value, 0) AS order_value
FROM orders o
LEFT JOIN customers c ON c.id = o.customer_id
LEFT JOIN employees e ON e.id = o.employee_id
LEFT JOIN shippers s ON s.id = o.shipper_id
LEFT JOIN (
    SELECT
        order_id,
        SUM(unit_price * quantity * (1 - discount)) AS order_value
    FROM order_details
    GROUP BY order_id
) ov ON ov.order_id = o.id;

-- ============================================================
-- 12. VIEW: PRODUCT STOCK MOVEMENT
-- Estimated net movement only; opening stock is not available here.
-- ============================================================
CREATE OR REPLACE VIEW v_product_stock AS
SELECT
    p.id AS product_id,
    p.product_name,
    p.category,
    p.reorder_level,
    COALESCE(SUM(CASE
        WHEN it.transaction_type = 1 THEN it.quantity
        WHEN it.transaction_type IN (2, 4) THEN -it.quantity
        ELSE 0
    END), 0) AS estimated_net_movement,
    COALESCE(SUM(CASE WHEN it.transaction_type = 3
        THEN it.quantity ELSE 0 END), 0) AS quantity_on_hold
FROM products p
LEFT JOIN inventory_transactions it ON it.product_id = p.id
GROUP BY p.id, p.product_name, p.category, p.reorder_level;

-- View checks
SELECT * FROM v_order_fulfilment ORDER BY order_date;
SELECT * FROM v_product_stock ORDER BY estimated_net_movement;

-- ============================================================
-- 13. MONTHLY SHIPPING DURATION / SHIPPED RATE FOR EXCEL CHART
-- Shipped percentage is not a late-order rate.
-- ============================================================
SELECT
    DATE_FORMAT(order_date, '%Y-%m') AS order_month,
    COUNT(*) AS total_orders,
    SUM(shipped_date IS NOT NULL) AS shipped_orders,
    SUM(shipped_date IS NULL) AS unshipped_orders,
    ROUND(100.0 * SUM(shipped_date IS NOT NULL) / NULLIF(COUNT(*), 0), 2)
        AS shipped_percentage,
    ROUND(AVG(CASE WHEN shipped_date IS NOT NULL
        THEN DATEDIFF(shipped_date, order_date) END), 2)
        AS avg_days_to_ship
FROM orders
GROUP BY DATE_FORMAT(order_date, '%Y-%m')
ORDER BY order_month;

-- ============================================================
-- 14. HAVING EXAMPLE FOR LARGE SHIPPERS
-- Current supplied dataset has fewer than 100 orders per shipper.
-- This query is executable but likely returns no rows.
-- Exact late-rate > 5% condition is impossible without required_date.
-- ============================================================
SELECT
    s.company AS shipper_name,
    COUNT(o.id) AS total_orders,
    ROUND(AVG(CASE WHEN o.shipped_date IS NOT NULL
        THEN DATEDIFF(o.shipped_date, o.order_date) END), 2)
        AS avg_days_to_ship
FROM shippers s
JOIN orders o ON o.shipper_id = s.id
GROUP BY s.id, s.company
HAVING COUNT(o.id) > 100
ORDER BY total_orders DESC;

-- ============================================================
-- 15. PROJECT SUMMARY / DATA QUALITY CHECKS
-- ============================================================
SELECT
    COUNT(*) AS total_orders,
    SUM(shipped_date IS NULL) AS unshipped_orders,
    SUM(shipped_date IS NOT NULL) AS shipped_orders,
    SUM(shipping_fee IS NULL) AS orders_missing_shipping_fee,
    SUM(order_date IS NULL) AS orders_missing_order_date
FROM orders;

SELECT
    COUNT(*) AS order_detail_rows,
    SUM(quantity IS NULL) AS null_quantities,
    SUM(unit_price IS NULL) AS null_unit_prices,
    SUM(discount IS NULL) AS null_discounts,
    SUM(discount < 0 OR discount > 1) AS discounts_outside_0_to_1
FROM order_details;

