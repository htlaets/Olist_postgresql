-- =============================================================================
-- Olist — Рекурсивные CTE и сложные многоуровневые CTE-пайплайны
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. РЕКУРСИВНЫЙ КАЛЕНДАРЬ (DATE SPINE) — генерация непрерывного ряда дат
--    Затем LEFT JOIN для поиска дней без заказов (пробелы в данных)
-- =============================================================================

WITH RECURSIVE date_spine AS (
    -- Якорный запрос: первая дата заказа в датасете
    SELECT MIN(order_purchase_timestamp)::DATE AS д FROM orders
    UNION ALL
    -- Рекурсивный шаг: добавляем по одному дню до последней даты
    SELECT д + 1
    FROM date_spine
    WHERE д < (SELECT MAX(order_purchase_timestamp)::DATE FROM orders)
),
daily_orders AS (
    SELECT
        order_purchase_timestamp::DATE AS дата_заказа,
        COUNT(*)                       AS заказов
    FROM orders
    GROUP BY 1
)
SELECT
    ds.д                                      AS дата,
    COALESCE(do.заказов, 0)                  AS заказов,
    TO_CHAR(ds.д, 'Day')                      AS день_недели,
    CASE WHEN COALESCE(do.заказов, 0) = 0 THEN TRUE ELSE FALSE END AS пробел_в_данных
FROM date_spine ds
LEFT JOIN daily_orders do ON do.дата_заказа = ds.д
ORDER BY ds.д;

-- =============================================================================
-- 2. УРОВНИ ПРОДАВЦОВ ПО ВЫРУЧКЕ — тиринговая классификация по месяцам
-- =============================================================================

WITH seller_monthly AS (
    SELECT
        oi.seller_id,
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS месяц,
        ROUND(SUM(oi.price)::NUMERIC, 2)                     AS выручка
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY oi.seller_id, месяц
),
tiered AS (
    SELECT
        seller_id,
        месяц,
        выручка,
        CASE
            WHEN выручка >= 10000 THEN 'Платина'
            WHEN выручка >= 5000  THEN 'Золото'
            WHEN выручка >= 1000  THEN 'Серебро'
            ELSE                       'Бронза'
        END AS уровень
    FROM seller_monthly
)
SELECT
    месяц,
    уровень,
    COUNT(DISTINCT seller_id)        AS продавцов,
    ROUND(SUM(выручка)::NUMERIC, 2) AS суммарная_выручка
FROM tiered
GROUP BY месяц, уровень
ORDER BY месяц, уровень;

-- =============================================================================
-- 3. МНОГОУРОВНЕВЫЙ CTE-ПАЙПЛАЙН — составной индекс качества заказа
--    Демонстрирует цепочку CTE для вычисления единой комплексной метрики
-- =============================================================================

WITH
-- Этап 1: базовые данные по заказу
order_base AS (
    SELECT
        o.order_id,
        o.order_purchase_timestamp,
        o.order_delivered_customer_date,
        o.order_estimated_delivery_date,
        o.order_status,
        r.review_score,
        op.payment_value
    FROM orders o
    LEFT JOIN order_reviews r   ON r.order_id  = o.order_id
    LEFT JOIN order_payments op ON op.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
),
-- Этап 2: вычисляем составные оценки
order_components AS (
    SELECT
        order_id,
        payment_value,
        review_score,
        -- Оценка доставки: 100 если вовремя, минус 5 за каждый день опоздания
        GREATEST(0,
            100 - GREATEST(0,
                EXTRACT(EPOCH FROM (order_delivered_customer_date - order_estimated_delivery_date))
                / 86400
            ) * 5
        )                              AS оценка_доставки,
        -- Оценка отзыва нормализована в диапазон 0-100
        COALESCE(review_score, 3) * 20 AS оценка_отзыва_норм
    FROM order_base
),
-- Этап 3: итоговый индекс качества
order_quality AS (
    SELECT
        order_id,
        payment_value,
        оценка_доставки,
        оценка_отзыва_норм,
        -- Взвешенное среднее: 60% доставка, 40% отзыв
        ROUND((оценка_доставки * 0.6 + оценка_отзыва_норм * 0.4)::NUMERIC, 2)
            AS индекс_качества
    FROM order_components
)
-- Финальный результат: распределение по бакетам качества
SELECT
    CASE
        WHEN индекс_качества >= 90 THEN 'Отлично (90-100)'
        WHEN индекс_качества >= 70 THEN 'Хорошо (70-89)'
        WHEN индекс_качества >= 50 THEN 'Удовлетворительно (50-69)'
        ELSE                             'Плохо (<50)'
    END                                                AS бакет_качества,
    COUNT(*)                                           AS заказов,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS доля_pct,
    ROUND(AVG(payment_value)::NUMERIC, 2)             AS средний_чек,
    ROUND(AVG(индекс_качества)::NUMERIC, 2)           AS средний_индекс_качества
FROM order_quality
GROUP BY бакет_качества
ORDER BY средний_индекс_качества DESC;
