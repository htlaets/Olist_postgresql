-- =============================================================================
-- Olist — Анализ временных рядов: сезонность, тренды, скользящие средние
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. ЕЖЕНЕДЕЛЬНАЯ ВЫРУЧКА с 4-недельным скользящим средним
-- =============================================================================

WITH weekly AS (
    SELECT
        DATE_TRUNC('week', o.order_purchase_timestamp)::DATE AS неделя,
        COUNT(DISTINCT o.order_id)                           AS заказов,
        ROUND(SUM(op.payment_value)::NUMERIC, 2)            AS выручка
    FROM orders o
    JOIN order_payments op ON op.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    неделя,
    заказов,
    выручка,
    ROUND(AVG(выручка) OVER (
        ORDER BY неделя ROWS BETWEEN 3 PRECEDING AND CURRENT ROW
    )::NUMERIC, 2)                                  AS скользящее_среднее_4н,
    ROUND(AVG(заказов) OVER (
        ORDER BY неделя ROWS BETWEEN 3 PRECEDING AND CURRENT ROW
    )::NUMERIC, 1)                                  AS скользящее_среднее_заказов_4н,
    -- Прирост неделя к неделе
    ROUND((выручка - LAG(выручка) OVER (ORDER BY неделя))
          * 100.0 / NULLIF(LAG(выручка) OVER (ORDER BY неделя), 0)
          ::NUMERIC, 2)                             AS прирост_нн_pct
FROM weekly
ORDER BY неделя;

-- =============================================================================
-- 2. ПАТТЕРН ПО ДНЯМ НЕДЕЛИ — среднее количество заказов по дням
-- =============================================================================

SELECT
    TO_CHAR(order_purchase_timestamp, 'Day') AS день_недели,
    EXTRACT(DOW FROM order_purchase_timestamp)::INT AS номер_дня,
    COUNT(*)                                         AS всего_заказов,
    ROUND(COUNT(*) / COUNT(DISTINCT order_purchase_timestamp::DATE)::NUMERIC, 1)
                                                     AS среднее_заказов_в_день
FROM orders
WHERE order_status = 'delivered'
GROUP BY день_недели, номер_дня
ORDER BY номер_дня;

-- =============================================================================
-- 3. ПАТТЕРН ПО ЧАСАМ СУТОК
-- =============================================================================

SELECT
    EXTRACT(HOUR FROM order_purchase_timestamp)::INT AS час,
    COUNT(*)                                          AS заказов,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) AS доля_pct
FROM orders
GROUP BY 1
ORDER BY 1;

-- =============================================================================
-- 4. ПОМЕСЯЧНЫЙ ПРИРОСТ с годовым сравнением
-- =============================================================================

WITH monthly AS (
    SELECT
        DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS месяц,
        COUNT(DISTINCT o.order_id)                            AS заказов,
        ROUND(SUM(op.payment_value)::NUMERIC, 2)             AS выручка
    FROM orders o
    JOIN order_payments op ON op.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY 1
)
SELECT
    месяц,
    заказов,
    выручка,
    -- Прирост к предыдущему месяцу (MoM)
    ROUND((выручка - LAG(выручка, 1) OVER (ORDER BY месяц))
          * 100.0 / NULLIF(LAG(выручка, 1) OVER (ORDER BY месяц), 0)
          ::NUMERIC, 2)                         AS прирост_мм_pct,
    -- Прирост к тому же месяцу прошлого года (YoY)
    ROUND((выручка - LAG(выручка, 12) OVER (ORDER BY месяц))
          * 100.0 / NULLIF(LAG(выручка, 12) OVER (ORDER BY месяц), 0)
          ::NUMERIC, 2)                         AS прирост_гг_pct,
    -- Нарастающий итог за год (YTD)
    SUM(выручка) OVER (
        PARTITION BY EXTRACT(YEAR FROM месяц)
        ORDER BY месяц
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    )                                           AS ytd_выручка
FROM monthly
ORDER BY месяц;

-- =============================================================================
-- 5. СЕЗОННОСТЬ — средняя выручка по месяцам года
-- =============================================================================

SELECT
    TO_CHAR(DATE_TRUNC('month', o.order_purchase_timestamp), 'Mon') AS название_месяца,
    EXTRACT(MONTH FROM o.order_purchase_timestamp)::INT              AS номер_месяца,
    COUNT(DISTINCT o.order_id)                                       AS всего_заказов,
    ROUND(AVG(выручка_за_месяц)::NUMERIC, 2)                       AS средняя_месячная_выручка
FROM orders o
JOIN order_payments op ON op.order_id = o.order_id
JOIN (
    SELECT DATE_TRUNC('month', o2.order_purchase_timestamp) AS мес,
           SUM(op2.payment_value) AS выручка_за_месяц
    FROM orders o2 JOIN order_payments op2 ON op2.order_id = o2.order_id
    WHERE o2.order_status = 'delivered'
    GROUP BY 1
) monthly_rev ON DATE_TRUNC('month', o.order_purchase_timestamp) = monthly_rev.мес
WHERE o.order_status = 'delivered'
GROUP BY название_месяца, номер_месяца
ORDER BY номер_месяца;
