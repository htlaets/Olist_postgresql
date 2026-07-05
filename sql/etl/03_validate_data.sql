-- =============================================================================
-- Olist — Проверка качества данных
-- Запускать после 02_load_data.sql, до начала анализа
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. ПРОВЕРКА NULL-ЗНАЧЕНИЙ в критических столбцах
-- =============================================================================

SELECT 'orders: NULL approved_at' AS проблема,
       COUNT(*) FILTER (WHERE order_approved_at IS NULL) AS кол_во,
       ROUND(COUNT(*) FILTER (WHERE order_approved_at IS NULL) * 100.0 / COUNT(*), 2) AS pct
FROM orders

UNION ALL

SELECT 'orders: NULL delivered_customer_date',
       COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL),
       ROUND(COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) * 100.0 / COUNT(*), 2)
FROM orders

UNION ALL

SELECT 'orders: NULL delivered_carrier_date',
       COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL),
       ROUND(COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NULL) * 100.0 / COUNT(*), 2)
FROM orders

UNION ALL

SELECT 'products: NULL category_name',
       COUNT(*) FILTER (WHERE product_category_name IS NULL),
       ROUND(COUNT(*) FILTER (WHERE product_category_name IS NULL) * 100.0 / COUNT(*), 2)
FROM products

UNION ALL

SELECT 'products: NULL weight',
       COUNT(*) FILTER (WHERE product_weight_g IS NULL),
       ROUND(COUNT(*) FILTER (WHERE product_weight_g IS NULL) * 100.0 / COUNT(*), 2)
FROM products;

-- =============================================================================
-- 2. ПРОВЕРКА ДУБЛИКАТОВ
-- =============================================================================

SELECT 'заказы с >1 покупателем' AS проверка,
       COUNT(*) AS нарушений
FROM (
    SELECT order_id
    FROM orders
    GROUP BY order_id
    HAVING COUNT(DISTINCT customer_id) > 1
) x;

SELECT 'заказы с >1 отзывом' AS проверка,
       COUNT(*) AS нарушений
FROM (
    SELECT order_id
    FROM order_reviews
    GROUP BY order_id
    HAVING COUNT(*) > 1
) x;

-- =============================================================================
-- 3. ЛОГИЧЕСКАЯ СОГЛАСОВАННОСТЬ ДАТ
-- =============================================================================

SELECT
    COUNT(*) FILTER (
        WHERE order_approved_at < order_purchase_timestamp
    ) AS подтверждено_до_покупки,

    COUNT(*) FILTER (
        WHERE order_delivered_carrier_date < order_approved_at
    ) AS отгружено_до_подтверждения,

    COUNT(*) FILTER (
        WHERE order_delivered_customer_date < order_delivered_carrier_date
    ) AS доставлено_до_отгрузки,

    COUNT(*) FILTER (
        WHERE order_delivered_customer_date > order_estimated_delivery_date
          AND order_status = 'delivered'
    ) AS просроченных_доставок
FROM orders;

-- =============================================================================
-- 4. ПРОВЕРКА ССЫЛОЧНОЙ ЦЕЛОСТНОСТИ
-- =============================================================================

SELECT 'осиротевшие order_items' AS проверка,
       COUNT(*) AS количество
FROM order_items oi
WHERE NOT EXISTS (
    SELECT 1
    FROM orders o
    WHERE o.order_id = oi.order_id
);

SELECT 'осиротевшие payments' AS проверка,
       COUNT(*) AS количество
FROM order_payments op
WHERE NOT EXISTS (
    SELECT 1
    FROM orders o
    WHERE o.order_id = op.order_id
);

-- =============================================================================
-- 5. РАСПРЕДЕЛЕНИЕ СТАТУСОВ
-- =============================================================================

SELECT
    order_status AS статус,
    COUNT(*) AS заказов,
    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (),
        2
    ) AS pct
FROM orders
GROUP BY order_status
ORDER BY заказов DESC;

-- =============================================================================
-- 6. СПОСОБЫ ОПЛАТЫ
-- =============================================================================

SELECT
    payment_type AS способ_оплаты,
    COUNT(*) AS платежей,
    ROUND(SUM(payment_value),2) AS сумма,
    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (),
        2
    ) AS pct
FROM order_payments
GROUP BY payment_type
ORDER BY платежей DESC;

-- =============================================================================
-- 7. ОЦЕНКИ ОТЗЫВОВ
-- =============================================================================

SELECT
    review_score AS оценка,
    COUNT(*) AS отзывов,
    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (),
        2
    ) AS pct
FROM order_reviews
GROUP BY review_score
ORDER BY review_score;

-- =============================================================================
-- 8. ВРЕМЕННОЙ ДИАПАЗОН
-- =============================================================================

SELECT
    MIN(order_purchase_timestamp) AS первый_заказ,
    MAX(order_purchase_timestamp) AS последний_заказ,
    COUNT(DISTINCT DATE_TRUNC('month', order_purchase_timestamp))
        AS активных_месяцев
FROM orders;