-- =============================================================================
-- Olist — Демонстрация продвинутых оконных функций
-- Покрывает: RANK, DENSE_RANK, LEAD/LAG, FIRST_VALUE, LAST_VALUE,
--            PERCENT_RANK, CUME_DIST, нарастающие итоги, оконные фреймы
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. РЕЙТИНГ ПРОДАВЦОВ внутри каждого штата (RANK vs DENSE_RANK)
-- =============================================================================

WITH seller_rev AS (
    SELECT
        s.seller_id,
        s.seller_state,
        ROUND(SUM(oi.price)::NUMERIC, 2) AS выручка
    FROM order_items oi
    JOIN orders o  ON o.order_id  = oi.order_id
    JOIN sellers s ON s.seller_id = oi.seller_id
    WHERE o.order_status = 'delivered'
    GROUP BY s.seller_id, s.seller_state
)
SELECT
    seller_state,
    seller_id,
    выручка,
    RANK()         OVER (PARTITION BY seller_state ORDER BY выручка DESC) AS ранг_в_штате,
    DENSE_RANK()   OVER (PARTITION BY seller_state ORDER BY выручка DESC) AS плотный_ранг_в_штате,
    PERCENT_RANK() OVER (PARTITION BY seller_state ORDER BY выручка DESC) AS перцентиль,
    CUME_DIST()    OVER (PARTITION BY seller_state ORDER BY выручка DESC) AS накопленная_доля
FROM seller_rev
ORDER BY seller_state, ранг_в_штате;

-- =============================================================================
-- 2. ИЗМЕНЕНИЕ ВЫРУЧКИ МЕСЯЦ К МЕСЯЦУ через LEAD/LAG
-- =============================================================================

WITH monthly_revenue AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS месяц,
        ROUND(SUM(op.payment_value)::NUMERIC, 2)             AS выручка
    FROM orders o
    JOIN order_payments op ON op.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    месяц,
    выручка,
    LAG(выручка)  OVER (ORDER BY месяц) AS выручка_пред_месяца,
    LEAD(выручка) OVER (ORDER BY месяц) AS выручка_след_месяца,
    выручка - LAG(выручка) OVER (ORDER BY месяц) AS абс_изменение,
    ROUND((выручка - LAG(выручка) OVER (ORDER BY месяц))
          * 100.0 / NULLIF(LAG(выручка) OVER (ORDER BY месяц), 0)
          ::NUMERIC, 2)                           AS прирост_мм_pct,
    -- Первое значение года для сравнения YTD
    FIRST_VALUE(выручка) OVER (
        PARTITION BY EXTRACT(YEAR FROM месяц)
        ORDER BY месяц
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                             AS выручка_первого_месяца_года,
    -- Нарастающий итог
    SUM(выручка) OVER (
        ORDER BY месяц
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                             AS нарастающий_итог
FROM monthly_revenue
ORDER BY месяц;

-- =============================================================================
-- 3. ПОСЛЕДОВАТЕЛЬНОСТЬ ПОКУПОК — интервалы между заказами
-- =============================================================================

WITH customer_orders AS (
    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp,
        ROW_NUMBER() OVER (
            PARTITION BY c.customer_unique_id
            ORDER BY o.order_purchase_timestamp
        ) AS номер_покупки
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
)
SELECT
    customer_unique_id,
    номер_покупки,
    order_purchase_timestamp,
    LAG(order_purchase_timestamp) OVER (
        PARTITION BY customer_unique_id ORDER BY order_purchase_timestamp
    )                                              AS предыдущая_покупка,
    ROUND(EXTRACT(EPOCH FROM (
        order_purchase_timestamp
        - LAG(order_purchase_timestamp) OVER (
            PARTITION BY customer_unique_id ORDER BY order_purchase_timestamp
          )
    )) / 86400::NUMERIC, 0)                        AS дней_с_последней_покупки
FROM customer_orders
WHERE номер_покупки > 1  -- только повторные покупатели
ORDER BY customer_unique_id, номер_покупки;

-- =============================================================================
-- 4. ЦЕНОВЫЕ ПЕРЦЕНТИЛИ ТОВАРОВ ВНУТРИ КАТЕГОРИИ
-- =============================================================================

SELECT
    COALESCE(t.category_name_english, p.product_category_name, 'Без категории') AS категория,
    p.product_id,
    oi.price,
    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY oi.price)
          OVER (PARTITION BY p.product_category_name)::NUMERIC, 2) AS цена_p25,
    ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY oi.price)
          OVER (PARTITION BY p.product_category_name)::NUMERIC, 2) AS медианная_цена,
    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY oi.price)
          OVER (PARTITION BY p.product_category_name)::NUMERIC, 2) AS цена_p75,
    ROUND(PERCENT_RANK() OVER (
        PARTITION BY p.product_category_name ORDER BY oi.price
    )::NUMERIC, 4)                                 AS ценовой_перцентиль_в_категории
FROM order_items oi
JOIN products p ON p.product_id = oi.product_id
LEFT JOIN product_category_translation t
    ON t.category_name_portuguese = p.product_category_name
ORDER BY категория, oi.price DESC
LIMIT 500;
