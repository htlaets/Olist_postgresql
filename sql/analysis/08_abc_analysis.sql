-- =============================================================================
-- Olist — ABC-анализ: продавцы и категории товаров
-- A = топ 80% выручки, B = следующие 15%, C = оставшиеся 5%
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. ABC-АНАЛИЗ ПРОДАВЦОВ (детальный)
-- =============================================================================

WITH seller_revenue AS (
    SELECT
        oi.seller_id,
        s.seller_city,
        s.seller_state,
        COUNT(DISTINCT oi.order_id)           AS заказов,
        COUNT(oi.order_item_id)               AS продано_позиций,
        ROUND(SUM(oi.price)::NUMERIC, 2)     AS выручка,
        ROUND(AVG(oi.price)::NUMERIC, 2)     AS средняя_цена
    FROM order_items oi
    JOIN orders o  ON o.order_id  = oi.order_id
    JOIN sellers s ON s.seller_id = oi.seller_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id, s.seller_city, s.seller_state
),

seller_ranked AS (
    SELECT
        *,
        SUM(выручка) OVER ()                                           AS общая_выручка,
        SUM(выручка) OVER (ORDER BY выручка DESC
                           ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                                                                       AS накопленная_выручка,
        ROUND(выручка * 100.0 / SUM(выручка) OVER (), 4)             AS доля_выручки_pct,
        ROW_NUMBER() OVER (ORDER BY выручка DESC)                      AS ранг
    FROM seller_revenue
)

SELECT
    seller_id,
    seller_city,
    seller_state,
    ранг,
    заказов,
    продано_позиций,
    выручка,
    доля_выручки_pct,
    ROUND(накопленная_выручка * 100.0 / общая_выручка, 2) AS накопленная_доля_pct,
    CASE
        WHEN накопленная_выручка / общая_выручка <= 0.80 THEN 'A'
        WHEN накопленная_выручка / общая_выручка <= 0.95 THEN 'B'
        ELSE 'C'
    END AS класс_abc
FROM seller_ranked
ORDER BY ранг;

-- =============================================================================
-- 2. СВОДКА ПО ABC-КЛАССАМ продавцов
-- =============================================================================

WITH seller_revenue AS (
    SELECT
        oi.seller_id,
        ROUND(SUM(oi.price)::NUMERIC, 2) AS выручка
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
seller_ranked AS (
    SELECT *,
        SUM(выручка) OVER () AS общая_выручка,
        SUM(выручка) OVER (ORDER BY выручка DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
            AS накопленная_выручка
    FROM seller_revenue
),
seller_abc AS (
    SELECT seller_id, выручка,
        CASE
            WHEN накопленная_выручка / общая_выручка <= 0.80 THEN 'A'
            WHEN накопленная_выручка / общая_выручка <= 0.95 THEN 'B'
            ELSE 'C'
        END AS класс_abc
    FROM seller_ranked
)
SELECT
    класс_abc,
    COUNT(*)                                              AS продавцов,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2)  AS доля_продавцов_pct,
    ROUND(SUM(выручка)::NUMERIC, 2)                      AS суммарная_выручка,
    ROUND(SUM(выручка) * 100.0 / SUM(SUM(выручка)) OVER (), 2) AS доля_выручки_pct,
    ROUND(AVG(выручка)::NUMERIC, 2)                      AS средняя_выручка_на_продавца
FROM seller_abc
GROUP BY класс_abc
ORDER BY класс_abc;

-- =============================================================================
-- 3. ABC-АНАЛИЗ КАТЕГОРИЙ ТОВАРОВ
-- =============================================================================

WITH category_revenue AS (
    SELECT
        COALESCE(t.category_name_english, p.product_category_name, 'Без категории') AS категория,
        COUNT(DISTINCT oi.order_id)            AS заказов,
        ROUND(SUM(oi.price)::NUMERIC, 2)      AS выручка
    FROM order_items oi
    JOIN orders o   ON o.order_id    = oi.order_id
    JOIN products p ON p.product_id  = oi.product_id
    LEFT JOIN product_category_translation t
        ON t.category_name_portuguese = p.product_category_name
    WHERE o.order_status = 'delivered'
    GROUP BY категория
),
category_ranked AS (
    SELECT *,
        SUM(выручка) OVER () AS итого,
        SUM(выручка) OVER (ORDER BY выручка DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
            AS нарастающая_выручка
    FROM category_revenue
)
SELECT
    категория,
    заказов,
    выручка,
    ROUND(выручка * 100.0 / итого, 2)              AS доля_выручки_pct,
    ROUND(нарастающая_выручка * 100.0 / итого, 2) AS накопленная_доля_pct,
    CASE
        WHEN нарастающая_выручка / итого <= 0.80 THEN 'A'
        WHEN нарастающая_выручка / итого <= 0.95 THEN 'B'
        ELSE 'C'
    END AS класс_abc
FROM category_ranked
ORDER BY выручка DESC;
