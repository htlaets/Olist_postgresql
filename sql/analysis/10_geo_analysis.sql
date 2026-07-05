-- =============================================================================
-- Olist — Географический анализ: выручка, доставка, продавцы по регионам
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. ВЫРУЧКА И ЗАКАЗЫ ПО ШТАТАМ (местонахождение покупателя)
-- =============================================================================

SELECT
    c.customer_state                               AS штат,
    COUNT(DISTINCT o.order_id)                     AS заказов,
    COUNT(DISTINCT c.customer_unique_id)           AS уникальных_покупателей,
    ROUND(SUM(op.payment_value)::NUMERIC, 2)      AS выручка_brl,
    ROUND(AVG(op.payment_value)::NUMERIC, 2)      AS средний_чек,
    ROUND(AVG(r.review_score)::NUMERIC, 2)        AS средняя_оценка,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )) / 86400
    )::NUMERIC, 1)                                 AS среднее_дней_доставки
FROM orders o
JOIN customers c       ON c.customer_id   = o.customer_id
JOIN order_payments op ON op.order_id     = o.order_id
LEFT JOIN order_reviews r ON r.order_id   = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY штат
ORDER BY выручка_brl DESC;

-- =============================================================================
-- 2. ТОРГОВЫЕ ПОТОКИ: штат продавца vs штат покупателя
-- =============================================================================

WITH trade_flows AS (
    SELECT
        s.seller_state                                AS штат_продавца,
        c.customer_state                              AS штат_покупателя,
        COUNT(DISTINCT oi.order_id)                   AS заказов,
        ROUND(SUM(oi.price)::NUMERIC, 2)             AS выручка,
        ROUND(AVG(oi.freight_value)::NUMERIC, 2)     AS средняя_доставка
    FROM order_items oi
    JOIN orders o    ON o.order_id    = oi.order_id
    JOIN sellers s   ON s.seller_id   = oi.seller_id
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY s.seller_state, c.customer_state
)
SELECT
    штат_продавца,
    штат_покупателя,
    заказов,
    выручка,
    средняя_доставка,
    CASE WHEN штат_продавца = штат_покупателя THEN 'внутри штата' ELSE 'между штатами' END AS тип_потока
FROM trade_flows
ORDER BY заказов DESC
LIMIT 30;

-- =============================================================================
-- 3. СРАВНЕНИЕ: ЗАКАЗЫ ВНУТРИ И МЕЖДУ ШТАТАМИ
-- =============================================================================

SELECT
    CASE WHEN s.seller_state = c.customer_state THEN 'Внутри штата' ELSE 'Между штатами' END AS тип_доставки,
    COUNT(DISTINCT oi.order_id)                    AS заказов,
    ROUND(AVG(oi.freight_value)::NUMERIC, 2)      AS средняя_стоимость_доставки,
    ROUND(AVG(oi.price)::NUMERIC, 2)              AS средняя_цена_товара,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (
            o.order_delivered_customer_date - o.order_purchase_timestamp
        )) / 86400
    )::NUMERIC, 1)                                 AS среднее_дней_доставки,
    ROUND(AVG(r.review_score)::NUMERIC, 2)        AS средняя_оценка
FROM order_items oi
JOIN orders o    ON o.order_id    = oi.order_id
JOIN sellers s   ON s.seller_id   = oi.seller_id
JOIN customers c ON c.customer_id = o.customer_id
LEFT JOIN order_reviews r ON r.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY тип_доставки
ORDER BY тип_доставки;

-- =============================================================================
-- 4. ТОП-20 ГОРОДОВ по объёму заказов
-- =============================================================================

SELECT
    c.customer_city                                AS город,
    c.customer_state                               AS штат,
    COUNT(DISTINCT o.order_id)                     AS заказов,
    ROUND(SUM(op.payment_value)::NUMERIC, 2)      AS выручка_brl,
    COUNT(DISTINCT c.customer_unique_id)           AS уникальных_покупателей
FROM orders o
JOIN customers c       ON c.customer_id = o.customer_id
JOIN order_payments op ON op.order_id   = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY город, штат
ORDER BY заказов DESC
LIMIT 20;

-- =============================================================================
-- 5. КОНЦЕНТРАЦИЯ ПРОДАВЦОВ — количество продавцов и выручка по штатам
-- =============================================================================

SELECT
    s.seller_state                                 AS штат,
    COUNT(DISTINCT s.seller_id)                    AS продавцов,
    COUNT(DISTINCT oi.order_id)                    AS заказов,
    ROUND(SUM(oi.price)::NUMERIC, 2)              AS выручка_brl,
    ROUND(SUM(oi.price) / COUNT(DISTINCT s.seller_id)::NUMERIC, 2) AS выручка_на_продавца
FROM order_items oi
JOIN orders o  ON o.order_id  = oi.order_id
JOIN sellers s ON s.seller_id = oi.seller_id
WHERE o.order_status = 'delivered'
GROUP BY штат
ORDER BY выручка_brl DESC;
