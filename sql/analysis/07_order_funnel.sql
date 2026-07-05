-- =============================================================================
-- Olist — Воронка статусов заказов и анализ цепочки доставки
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. ВОРОНКА СТАТУСОВ — сколько заказов доходит до каждого этапа
-- =============================================================================

WITH funnel_stages AS (
    SELECT
        COUNT(*)                                                          AS создано,
        COUNT(*) FILTER (WHERE order_status != 'canceled')               AS не_отменено,
        COUNT(*) FILTER (WHERE order_approved_at IS NOT NULL)            AS подтверждено,
        COUNT(*) FILTER (WHERE order_delivered_carrier_date IS NOT NULL) AS отгружено,
        COUNT(*) FILTER (WHERE order_status = 'delivered')               AS доставлено
    FROM orders
)
SELECT
    этап,
    заказов,
    ROUND(заказов * 100.0 / LAG(заказов, 1, заказов) OVER (ORDER BY шаг), 2) AS конверсия_от_предыдущего_pct,
    ROUND(заказов * 100.0 / MAX(заказов) OVER (), 2)                          AS доля_от_всех_pct
FROM (
    VALUES
        (1, 'Создано',      (SELECT создано      FROM funnel_stages)),
        (2, 'Не отменено',  (SELECT не_отменено  FROM funnel_stages)),
        (3, 'Подтверждено', (SELECT подтверждено FROM funnel_stages)),
        (4, 'Отгружено',    (SELECT отгружено    FROM funnel_stages)),
        (5, 'Доставлено',   (SELECT доставлено   FROM funnel_stages))
) AS t(шаг, этап, заказов)
ORDER BY шаг;

-- =============================================================================
-- 2. ВРЕМЯ НА КАЖДОМ ЭТАПЕ (медиана, среднее, p95)
-- =============================================================================

SELECT
    'Покупка → Подтверждение' AS этап,
    ROUND(AVG(EXTRACT(EPOCH FROM (order_approved_at - order_purchase_timestamp))/3600)::NUMERIC, 1) AS среднее_часов,
    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (order_approved_at - order_purchase_timestamp))/3600)::NUMERIC, 1) AS медиана_часов,
    ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (order_approved_at - order_purchase_timestamp))/3600)::NUMERIC, 1) AS p95_часов
FROM orders
WHERE order_approved_at IS NOT NULL

UNION ALL

SELECT
    'Подтверждение → Перевозчик',
    ROUND(AVG(EXTRACT(EPOCH FROM (order_delivered_carrier_date - order_approved_at))/3600)::NUMERIC, 1),
    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (order_delivered_carrier_date - order_approved_at))/3600)::NUMERIC, 1),
    ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (order_delivered_carrier_date - order_approved_at))/3600)::NUMERIC, 1)
FROM orders
WHERE order_delivered_carrier_date IS NOT NULL AND order_approved_at IS NOT NULL

UNION ALL

SELECT
    'Перевозчик → Покупатель',
    ROUND(AVG(EXTRACT(EPOCH FROM (order_delivered_customer_date - order_delivered_carrier_date))/3600)::NUMERIC, 1),
    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (order_delivered_customer_date - order_delivered_carrier_date))/3600)::NUMERIC, 1),
    ROUND(PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY EXTRACT(EPOCH FROM (order_delivered_customer_date - order_delivered_carrier_date))/3600)::NUMERIC, 1)
FROM orders
WHERE order_delivered_customer_date IS NOT NULL AND order_delivered_carrier_date IS NOT NULL;

-- =============================================================================
-- 3. АНАЛИЗ ОТМЕН — на каком этапе отменяется заказ
-- =============================================================================

SELECT
    CASE
        WHEN order_approved_at IS NULL             THEN 'Отменён до подтверждения'
        WHEN order_delivered_carrier_date IS NULL  THEN 'Отменён после подтверждения'
        ELSE                                            'Отменён после отгрузки'
    END                AS этап_отмены,
    COUNT(*)           AS заказов,
    ROUND(AVG(EXTRACT(EPOCH FROM (NOW() - order_purchase_timestamp))/86400)::NUMERIC, 1)
                       AS среднее_дней_с_покупки
FROM orders
WHERE order_status = 'canceled'
GROUP BY 1
ORDER BY заказов DESC;

-- =============================================================================
-- 4. ДОЛЯ ОПОЗДАНИЙ ПО ШТАТАМ (местонахождение покупателя)
-- =============================================================================

SELECT
    c.customer_state                                AS штат,
    COUNT(*)                                        AS доставлено,
    COUNT(*) FILTER (
        WHERE o.order_delivered_customer_date > o.order_estimated_delivery_date
    )                                               AS с_опозданием,
    ROUND(COUNT(*) FILTER (
        WHERE o.order_delivered_customer_date > o.order_estimated_delivery_date
    ) * 100.0 / NULLIF(COUNT(*), 0), 2)            AS доля_опозданий_pct,
    ROUND(AVG(EXTRACT(EPOCH FROM (
        o.order_delivered_customer_date - o.order_purchase_timestamp
    ))/86400)::NUMERIC, 1)                          AS среднее_дней_доставки
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY штат
HAVING COUNT(*) >= 100  -- исключаем штаты с малым числом заказов (нестабильный %)
ORDER BY доля_опозданий_pct DESC;
