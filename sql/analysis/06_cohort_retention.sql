-- =============================================================================
-- Olist — Когортный анализ удержания покупателей по месяцам
-- =============================================================================

SET search_path TO olist;

WITH customer_first_order AS (

    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp))::DATE AS месяц_когорты

    FROM orders o
    JOIN customers c
        ON c.customer_id = o.customer_id

    WHERE o.order_status='delivered'

    GROUP BY c.customer_unique_id

),

customer_activity AS (

    SELECT DISTINCT

        c.customer_unique_id,

        DATE_TRUNC(
            'month',
            o.order_purchase_timestamp
        )::DATE AS месяц_активности

    FROM orders o

    JOIN customers c
        ON c.customer_id=o.customer_id

    WHERE o.order_status='delivered'

),

cohort_data AS (

SELECT

cf.месяц_когорты,

(
EXTRACT(YEAR FROM ca.месяц_активности)
-
EXTRACT(YEAR FROM cf.месяц_когорты)
)*12

+

(
EXTRACT(MONTH FROM ca.месяц_активности)
-
EXTRACT(MONTH FROM cf.месяц_когорты)
)

AS индекс_месяца,

COUNT(DISTINCT ca.customer_unique_id)
AS активных_покупателей

FROM customer_first_order cf

JOIN customer_activity ca
USING(customer_unique_id)

GROUP BY
cf.месяц_когорты,
индекс_месяца

),

cohort_sizes AS (

SELECT

месяц_когорты,

COUNT(*) AS размер_когорты

FROM customer_first_order

GROUP BY месяц_когорты

)

SELECT

cd.месяц_когорты,

cs.размер_когорты,

cd.индекс_месяца,

cd.активных_покупателей,

ROUND(

cd.активных_покупателей*100.0
/
cs.размер_когорты

,2)

AS удержание_pct

FROM cohort_data cd

JOIN cohort_sizes cs
USING(месяц_когорты)

WHERE
cd.индекс_месяца BETWEEN 0 AND 11

AND cd.месяц_когорты>='2017-01-01'

ORDER BY
cd.месяц_когорты,
cd.индекс_месяца;
-- =============================================================================
-- СВОДКА ПО КОГОРТАМ: среднее удержание по индексу месяца
-- =============================================================================

WITH customer_first_order AS (

    SELECT
        c.customer_unique_id,
        DATE_TRUNC('month', MIN(o.order_purchase_timestamp))::DATE AS месяц_когорты

    FROM orders o
    JOIN customers c
        ON c.customer_id = o.customer_id

    WHERE o.order_status = 'delivered'

    GROUP BY c.customer_unique_id

),

customer_activity AS (

    SELECT DISTINCT

        c.customer_unique_id,

        DATE_TRUNC(
            'month',
            o.order_purchase_timestamp
        )::DATE AS месяц_активности

    FROM orders o
    JOIN customers c
        ON c.customer_id = o.customer_id

    WHERE o.order_status = 'delivered'

),

cohort_data AS (

    SELECT

        cf.месяц_когорты,

        (
            EXTRACT(YEAR FROM ca.месяц_активности)
            - EXTRACT(YEAR FROM cf.месяц_когорты)
        ) * 12 +

        (
            EXTRACT(MONTH FROM ca.месяц_активности)
            - EXTRACT(MONTH FROM cf.месяц_когорты)
        )

        AS индекс_месяца,

        COUNT(DISTINCT ca.customer_unique_id)
            AS активных_покупателей

    FROM customer_first_order cf

    JOIN customer_activity ca
        USING(customer_unique_id)

    GROUP BY
        cf.месяц_когорты,
        индекс_месяца

),

cohort_sizes AS (

    SELECT
        месяц_когорты,
        COUNT(*) AS размер_когорты

    FROM customer_first_order

    GROUP BY месяц_когорты

)

SELECT

    индекс_месяца,

    ROUND(
        AVG(
            активных_покупателей * 100.0
            / размер_когорты
        ),
        2
    ) AS среднее_удержание_pct,

    COUNT(DISTINCT cd.месяц_когорты)
        AS когорт_в_выборке

FROM cohort_data cd

JOIN cohort_sizes cs
USING(месяц_когорты)

WHERE индекс_месяца BETWEEN 0 AND 11

GROUP BY индекс_месяца

ORDER BY индекс_месяца;