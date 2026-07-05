-- =============================================================================
-- Olist — Материализованные представления для тяжёлых агрегаций
-- Обновление: REFRESH MATERIALIZED VIEW CONCURRENTLY olist.<имя_представления>;
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. mv_seller_metrics — предагрегированные KPI продавцов
-- =============================================================================

DROP MATERIALIZED VIEW IF EXISTS mv_seller_metrics;

CREATE MATERIALIZED VIEW mv_seller_metrics AS
SELECT
    s.seller_id,
    s.seller_state,
    s.seller_city,
    COUNT(DISTINCT oi.order_id)                     AS всего_заказов,
    COUNT(oi.order_item_id)                         AS продано_позиций,
    ROUND(SUM(oi.price)::NUMERIC, 2)               AS суммарная_выручка,
    ROUND(AVG(oi.price)::NUMERIC, 2)               AS средняя_цена_товара,
    ROUND(AVG(oi.freight_value)::NUMERIC, 2)       AS средняя_доставка,
    ROUND(AVG(r.review_score)::NUMERIC, 2)         AS средняя_оценка,
    COUNT(DISTINCT r.review_id)                     AS всего_отзывов,
    COUNT(DISTINCT p.product_category_name)         AS кол_во_категорий,
    MIN(o.order_purchase_timestamp)::DATE           AS дата_первой_продажи,
    MAX(o.order_purchase_timestamp)::DATE           AS дата_последней_продажи,
    -- Количество дней активности продавца
    MAX(o.order_purchase_timestamp)::DATE
        - MIN(o.order_purchase_timestamp)::DATE     AS дней_активности
FROM order_items oi
JOIN orders o   ON o.order_id    = oi.order_id
JOIN sellers s  ON s.seller_id   = oi.seller_id
JOIN products p ON p.product_id  = oi.product_id
LEFT JOIN order_reviews r ON r.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY s.seller_id, s.seller_state, s.seller_city
WITH DATA;

CREATE UNIQUE INDEX ON mv_seller_metrics(seller_id);
CREATE INDEX ON mv_seller_metrics(seller_state);
CREATE INDEX ON mv_seller_metrics(суммарная_выручка DESC);

-- =============================================================================
-- 2. mv_monthly_kpis — ежемесячные бизнес-метрики для дашбордов
-- =============================================================================

DROP MATERIALIZED VIEW IF EXISTS mv_monthly_kpis;

CREATE MATERIALIZED VIEW mv_monthly_kpis AS
WITH base AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS месяц,
        o.order_id,
        c.customer_unique_id,
        op.payment_value,
        op.payment_type,
        oi.price,
        oi.freight_value,
        r.review_score,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date
    FROM orders o
    JOIN customers c       ON c.customer_id   = o.customer_id
    JOIN order_payments op ON op.order_id     = o.order_id
    JOIN order_items oi    ON oi.order_id     = o.order_id
    LEFT JOIN order_reviews r ON r.order_id   = o.order_id
    WHERE o.order_status = 'delivered'
)
SELECT
    месяц,
    COUNT(DISTINCT order_id)                                     AS заказов,
    COUNT(DISTINCT customer_unique_id)                           AS уникальных_покупателей,
    ROUND(SUM(payment_value)::NUMERIC, 2)                       AS gmv,
    ROUND(AVG(payment_value)::NUMERIC, 2)                       AS средний_чек,
    ROUND(AVG(price)::NUMERIC, 2)                               AS средняя_цена_товара,
    ROUND(AVG(freight_value)::NUMERIC, 2)                       AS средняя_доставка,
    ROUND(AVG(review_score)::NUMERIC, 2)                        AS средняя_оценка,
    COUNT(*) FILTER (WHERE payment_type = 'credit_card') * 100.0
        / NULLIF(COUNT(*), 0)                                    AS доля_кредитных_карт_pct,
    COUNT(*) FILTER (
        WHERE order_delivered_customer_date > order_estimated_delivery_date
    ) * 100.0 / NULLIF(COUNT(order_delivered_customer_date), 0) AS доля_опозданий_pct
FROM base
GROUP BY месяц
WITH DATA;

CREATE UNIQUE INDEX ON mv_monthly_kpis(месяц);

-- =============================================================================
-- 3. mv_category_performance — метрики по категориям товаров
-- =============================================================================

DROP MATERIALIZED VIEW IF EXISTS mv_category_performance;

CREATE MATERIALIZED VIEW mv_category_performance AS
SELECT
    COALESCE(t.category_name_english, p.product_category_name, 'Без категории') AS категория_en,
    p.product_category_name                                AS категория_pt,
    COUNT(DISTINCT p.product_id)                           AS уникальных_товаров,
    COUNT(DISTINCT oi.order_id)                            AS заказов,
    COUNT(DISTINCT oi.seller_id)                           AS продавцов,
    ROUND(SUM(oi.price)::NUMERIC, 2)                      AS выручка,
    ROUND(AVG(oi.price)::NUMERIC, 2)                      AS средняя_цена,
    ROUND(AVG(oi.freight_value)::NUMERIC, 2)              AS средняя_доставка,
    ROUND(AVG(r.review_score)::NUMERIC, 2)                AS средняя_оценка,
    ROUND(AVG(p.product_weight_g)::NUMERIC, 0)            AS средний_вес_г
FROM order_items oi
JOIN orders o   ON o.order_id    = oi.order_id
JOIN products p ON p.product_id  = oi.product_id
LEFT JOIN product_category_translation t
    ON t.category_name_portuguese = p.product_category_name
LEFT JOIN order_reviews r ON r.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY категория_en, категория_pt
WITH DATA;

CREATE UNIQUE INDEX ON mv_category_performance(категория_en);
CREATE INDEX ON mv_category_performance(выручка DESC);

-- =============================================================================
-- Проверка
-- =============================================================================

SELECT 'mv_seller_metrics'      AS представление, COUNT(*) AS строк FROM mv_seller_metrics
UNION ALL
SELECT 'mv_monthly_kpis',                         COUNT(*) FROM mv_monthly_kpis
UNION ALL
SELECT 'mv_category_performance',                 COUNT(*) FROM mv_category_performance;
