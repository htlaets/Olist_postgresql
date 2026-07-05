-- =============================================================================
-- Olist — Оптимизация запросов с EXPLAIN ANALYZE
-- Демонстрирует паттерны «до/после» и проверку использования индексов
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- КАК ИСПОЛЬЗОВАТЬ ЭТОТ ФАЙЛ
-- Запускайте каждый блок EXPLAIN ANALYZE в psql или pgAdmin.
-- Смотрите: actual rows, loops, buffers (включить: SET track_io_timing = on)
-- =============================================================================

-- Включаем замер I/O
SET track_io_timing = on;

-- =============================================================================
-- ПРИМЕР 1: Медленный запрос — полный seq scan по таблице orders
-- =============================================================================

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT COUNT(*)
FROM orders
WHERE order_purchase_timestamp >= '2018-01-01'
  AND order_purchase_timestamp < '2018-07-01'
  AND order_status = 'delivered';
-- Ожидаем: использование idx_orders_purchase_ts или idx_orders_status

-- =============================================================================
-- ПРИМЕР 2: Выручка по категориям — проверяем порядок джойнов и индексы
-- =============================================================================

EXPLAIN (ANALYZE, BUFFERS, FORMAT TEXT)
SELECT
    COALESCE(t.category_name_english, 'Без категории') AS категория,
    COUNT(DISTINCT oi.order_id)                         AS заказов,
    SUM(oi.price)                                       AS выручка
FROM order_items oi
JOIN orders o   ON o.order_id   = oi.order_id
JOIN products p ON p.product_id = oi.product_id
LEFT JOIN product_category_translation t
    ON t.category_name_portuguese = p.product_category_name
WHERE o.order_status = 'delivered'
GROUP BY категория
ORDER BY выручка DESC;

-- =============================================================================
-- ПРИМЕР 3: АНТИПАТТЕРН — коррелированный подзапрос (медленно)
-- =============================================================================

-- ПЛОХО: N+1 коррелированный подзапрос
EXPLAIN (ANALYZE, FORMAT TEXT)
SELECT
    seller_id,
    (SELECT COUNT(*) FROM order_items oi2
     WHERE oi2.seller_id = oi.seller_id) AS кол_во_позиций
FROM order_items oi
GROUP BY seller_id
LIMIT 10;

-- =============================================================================
-- ПРИМЕР 3 ИСПРАВЛЕН: Оконная функция вместо коррелированного подзапроса (быстро)
-- =============================================================================

EXPLAIN (ANALYZE, FORMAT TEXT)
SELECT DISTINCT
    seller_id,
    COUNT(*) OVER (PARTITION BY seller_id) AS кол_во_позиций
FROM order_items
LIMIT 10;

-- =============================================================================
-- ПРИМЕР 4: Частичный индекс (partial index)
-- Заказы без даты доставки — частый фильтр в операционных запросах
-- =============================================================================

-- Создаём частичный индекс только по недоставленным заказам
CREATE INDEX IF NOT EXISTS idx_orders_undelivered
    ON orders(order_purchase_timestamp)
    WHERE order_delivered_customer_date IS NULL;

EXPLAIN (ANALYZE, BUFFERS)
SELECT order_id, order_status, order_purchase_timestamp
FROM orders
WHERE order_delivered_customer_date IS NULL
  AND order_purchase_timestamp >= '2018-01-01'
ORDER BY order_purchase_timestamp DESC;

-- =============================================================================
-- ПРИМЕР 5: Покрывающий индекс (covering index) — исключаем обращение к heap
-- =============================================================================

-- Покрывающий индекс: все нужные столбцы в индексе — heap не читается
CREATE INDEX IF NOT EXISTS idx_order_items_seller_covering
    ON order_items(seller_id)
    INCLUDE (price, freight_value, order_id);

EXPLAIN (ANALYZE, BUFFERS)
SELECT seller_id, SUM(price), SUM(freight_value), COUNT(DISTINCT order_id)
FROM order_items
GROUP BY seller_id
ORDER BY SUM(price) DESC
LIMIT 20;

-- =============================================================================
-- СТАТИСТИКА: актуализируем статистику планировщика
-- =============================================================================

ANALYZE orders;
ANALYZE order_items;
ANALYZE order_payments;

-- Размеры таблиц и оценки количества строк
SELECT
    relname                                              AS таблица,
    reltuples::BIGINT                                    AS строк_оценка,
    pg_size_pretty(pg_total_relation_size(oid))         AS размер_всего,
    pg_size_pretty(pg_relation_size(oid))               AS размер_таблицы,
    pg_size_pretty(pg_indexes_size(oid))                AS размер_индексов
FROM pg_class
WHERE relnamespace = (SELECT oid FROM pg_namespace WHERE nspname = 'olist')
  AND relkind = 'r'
ORDER BY pg_total_relation_size(oid) DESC;
