-- =============================================================================
-- Olist — RFM-сегментация покупателей
-- Recency · Frequency · Monetary
-- =============================================================================

SET search_path TO olist;

WITH customer_orders AS (

    SELECT
        c.customer_unique_id,
        o.order_purchase_timestamp::DATE AS дата_заказа,
        op.payment_value

    FROM orders o

    JOIN customers c
        ON c.customer_id = o.customer_id

    JOIN order_payments op
        ON op.order_id = o.order_id

    WHERE o.order_status='delivered'

),

rfm_raw AS (

    SELECT

        customer_unique_id,

        (
            SELECT MAX(дата_заказа)
            FROM customer_orders
        ) - MAX(дата_заказа)
            AS давность_дней,

        COUNT(DISTINCT дата_заказа)
            AS частота,

        ROUND(SUM(payment_value)::NUMERIC,2)
            AS сумма

    FROM customer_orders

    GROUP BY customer_unique_id

),

rfm_scored AS (

    SELECT

        customer_unique_id,

        давность_дней,

        частота,

        сумма,

        6-NTILE(5)
        OVER(
            ORDER BY давность_дней DESC
        )
        AS r_score,

        NTILE(5)
        OVER(
            ORDER BY частота ASC
        )
        AS f_score,

        NTILE(5)
        OVER(
            ORDER BY сумма ASC
        )
        AS m_score

    FROM rfm_raw

),

rfm_segments AS (

SELECT

customer_unique_id,

давность_дней,

частота,

сумма,

r_score,

f_score,

m_score,

ROUND(

(r_score+f_score+m_score)/3.0

,2)

AS rfm_avg,

CASE

WHEN r_score>=4
AND f_score>=4
AND m_score>=4

THEN 'Чемпионы'

WHEN r_score>=3
AND f_score>=3

THEN 'Лояльные'

WHEN r_score>=4
AND f_score<=2

THEN 'Новые покупатели'
            WHEN r_score >= 3
                 AND f_score <= 2
                 AND m_score >= 3
                THEN 'Потенциально лояльные'

            WHEN r_score <= 2
                 AND f_score >= 4
                THEN 'Под угрозой оттока'

            WHEN r_score <= 2
                 AND f_score >= 2
                THEN 'Засыпающие'

            WHEN r_score = 1
                 AND f_score = 1
                THEN 'Потерянные'

            ELSE 'Требуют внимания'

        END AS сегмент

    FROM rfm_scored

)

-- =============================================================================
-- РЕЗУЛЬТАТ
-- =============================================================================

SELECT

    сегмент,

    COUNT(*) AS покупателей,

    ROUND(
        COUNT(*) * 100.0 /
        SUM(COUNT(*)) OVER (),
        2
    ) AS доля_pct,

    ROUND(
        AVG(сумма)::NUMERIC,
        2
    ) AS средняя_сумма,

    ROUND(
        AVG(давность_дней)::NUMERIC,
        1
    ) AS средняя_давность_дней,

    ROUND(
        AVG(частота)::NUMERIC,
        2
    ) AS средняя_частота,

    ROUND(
        AVG(r_score)::NUMERIC,
        2
    ) AS avg_r,

    ROUND(
        AVG(f_score)::NUMERIC,
        2
    ) AS avg_f,

    ROUND(
        AVG(m_score)::NUMERIC,
        2
    ) AS avg_m

FROM rfm_segments

GROUP BY сегмент

ORDER BY средняя_сумма DESC;

-- =============================================================================
-- Для экспорта полной таблицы сегментов
-- =============================================================================

-- SELECT *
-- FROM rfm_segments
-- ORDER BY rfm_avg DESC;