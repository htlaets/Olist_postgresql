-- =============================================================================
-- Olist — Разведочный анализ данных (EDA)
-- Цель: понять структуру датасета, распределения, качество данных
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- 1. ОБЩИЙ ОБЗОР ДАТАСЕТА
-- =============================================================================

SELECT
    (SELECT COUNT(*) FROM orders) AS всего_заказов,
    (SELECT COUNT(DISTINCT customer_unique_id) FROM customers) AS уникальных_покупателей,
    (SELECT COUNT(*) FROM sellers) AS всего_продавцов,
    (SELECT COUNT(*) FROM products) AS всего_товаров,
    (SELECT COUNT(*) FROM order_items) AS позиций_заказов,
    (SELECT ROUND(SUM(payment_value)::NUMERIC,2) FROM order_payments) AS gmv_brl;

-- =============================================================================
-- 2. ДИНАМИКА ЗАКАЗОВ ПО МЕСЯЦАМ
-- =============================================================================

SELECT
    DATE_TRUNC('month', o.order_purchase_timestamp)::DATE AS месяц,
    COUNT(DISTINCT o.order_id) AS заказов,
    COUNT(DISTINCT o.customer_id) AS покупателей,
    ROUND(SUM(op.payment_value)::NUMERIC,2) AS выручка_brl,
    ROUND(AVG(op.payment_value)::NUMERIC,2) AS средний_чек
FROM orders o
JOIN order_payments op
    ON op.order_id = o.order_id
WHERE o.order_status='delivered'
GROUP BY 1
ORDER BY 1;

-- =============================================================================
-- 3. ТОП-10 КАТЕГОРИЙ
-- =============================================================================

SELECT
    COALESCE(
        t.category_name_english,
        p.product_category_name,
        'Без категории'
    ) AS категория,

    COUNT(DISTINCT oi.order_id) AS заказов,

    SUM(oi.price)::NUMERIC(12,2) AS выручка_brl,

    ROUND(AVG(oi.price)::NUMERIC,2) AS средняя_цена,

    ROUND(AVG(oi.freight_value)::NUMERIC,2) AS средняя_доставка

FROM order_items oi

JOIN orders o
ON o.order_id=oi.order_id

JOIN products p
ON p.product_id=oi.product_id

LEFT JOIN product_category_translation t
ON t.category_name_portuguese=p.product_category_name

WHERE o.order_status='delivered'

GROUP BY 1

ORDER BY выручка_brl DESC

LIMIT 10;

-- =============================================================================
-- 4. ТОП-10 ШТАТОВ
-- =============================================================================

SELECT
    c.customer_state AS штат,

    COUNT(DISTINCT o.order_id) AS заказов,

    ROUND(SUM(op.payment_value)::NUMERIC,2) AS выручка_brl,

    ROUND(AVG(op.payment_value)::NUMERIC,2) AS средний_чек

FROM orders o

JOIN customers c
ON c.customer_id=o.customer_id

JOIN order_payments op
ON op.order_id=o.order_id

WHERE o.order_status='delivered'

GROUP BY 1

ORDER BY заказов DESC

LIMIT 10;

-- =============================================================================
-- 5. ПОКАЗАТЕЛИ ДОСТАВКИ
-- =============================================================================

SELECT

COUNT(*) AS доставлено_заказов,

COUNT(*) FILTER(
WHERE order_delivered_customer_date<=order_estimated_delivery_date
) AS вовремя,

COUNT(*) FILTER(
WHERE order_delivered_customer_date>order_estimated_delivery_date
) AS с_опозданием,

ROUND(

COUNT(*) FILTER(
WHERE order_delivered_customer_date>order_estimated_delivery_date
)

*100.0/COUNT(*)

,2)

AS доля_опозданий_pct,

ROUND(

AVG(
EXTRACT(EPOCH FROM(
order_delivered_customer_date-order_purchase_timestamp
))/86400
)::NUMERIC

,1)

AS среднее_дней,

ROUND(

MIN(
EXTRACT(EPOCH FROM(
order_delivered_customer_date-order_purchase_timestamp
))/86400
)::NUMERIC

,1)

AS мин_дней,

ROUND(

MAX(
EXTRACT(EPOCH FROM(
order_delivered_customer_date-order_purchase_timestamp
))/86400
)::NUMERIC

,1)

AS макс_дней

FROM orders

WHERE order_status='delivered'

AND order_delivered_customer_date IS NOT NULL;

-- =============================================================================
-- 6. СКОРОСТЬ ДОСТАВКИ И ОТЗЫВЫ
-- =============================================================================

WITH delivery_stats AS (

SELECT

o.order_id,

EXTRACT(EPOCH FROM(

o.order_delivered_customer_date-o.order_purchase_timestamp

))/86400 AS дней_доставки

FROM orders o

WHERE o.order_status='delivered'

AND o.order_delivered_customer_date IS NOT NULL

)

SELECT

CASE

WHEN дней_доставки<=5 THEN '≤5 дней'
WHEN дней_доставки<=10 THEN '6-10 дней'
WHEN дней_доставки<=20 THEN '11-20 дней'
WHEN дней_доставки<=30 THEN '21-30 дней'

ELSE '>30 дней'

END AS скорость_доставки,

COUNT(*) AS заказов,

ROUND(AVG(r.review_score)::NUMERIC,2) AS средняя_оценка

FROM delivery_stats ds

JOIN order_reviews r

ON r.order_id=ds.order_id

GROUP BY 1

ORDER BY MIN(дней_доставки);

-- =============================================================================
-- 7. АНАЛИЗ РАССРОЧКИ
-- =============================================================================

SELECT

payment_installments AS количество_платежей,

COUNT(*) AS заказов,

ROUND(AVG(payment_value)::NUMERIC,2) AS средняя_сумма,

ROUND(SUM(payment_value)::NUMERIC,2) AS итого

FROM order_payments

WHERE payment_type='credit_card'

GROUP BY 1

ORDER BY 1;