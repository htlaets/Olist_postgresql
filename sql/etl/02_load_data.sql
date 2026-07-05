-- =============================================================================
-- Olist — Загрузка данных из CSV через COPY
-- =============================================================================

SET search_path TO olist;

-- =============================================================================
-- Порядок загрузки: сначала справочники, затем факты
-- =============================================================================

-- 1. Геолокация
TRUNCATE TABLE geolocation RESTART IDENTITY CASCADE;
COPY geolocation (zip_code_prefix, lat, lng, city, state)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_geolocation_dataset.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');

-- 2. Переводы категорий
TRUNCATE TABLE product_category_translation RESTART IDENTITY CASCADE;
COPY product_category_translation (category_name_portuguese, category_name_english)
FROM 'D:/Python/Olist_postgresql/data/raw/product_category_name_translation.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');

-- 3. Покупатели
TRUNCATE TABLE customers RESTART IDENTITY CASCADE;
COPY customers (
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    customer_city,
    customer_state
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_customers_dataset.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');

-- 4. Продавцы
TRUNCATE TABLE sellers RESTART IDENTITY CASCADE;
COPY sellers (
    seller_id,
    seller_zip_code_prefix,
    seller_city,
    seller_state
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_sellers_dataset.csv'
WITH (FORMAT csv, HEADER true, DELIMITER ',', ENCODING 'UTF8');

-- 5. Товары
ALTER TABLE products DISABLE TRIGGER ALL;

TRUNCATE TABLE products RESTART IDENTITY CASCADE;

COPY products (
    product_id,
    product_category_name,
    product_name_length,
    product_description_length,
    product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_products_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    NULL '',
    ENCODING 'UTF8'
);

ALTER TABLE products ENABLE TRIGGER ALL;

-- 6. Заказы
TRUNCATE TABLE orders RESTART IDENTITY CASCADE;

COPY orders (
    order_id,
    customer_id,
    order_status,
    order_purchase_timestamp,
    order_approved_at,
    order_delivered_carrier_date,
    order_delivered_customer_date,
    order_estimated_delivery_date
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_orders_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    NULL '',
    ENCODING 'UTF8'
);

-- 7. Позиции заказов
TRUNCATE TABLE order_items RESTART IDENTITY CASCADE;

COPY order_items (
    order_id,
    order_item_id,
    product_id,
    seller_id,
    shipping_limit_date,
    price,
    freight_value
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_order_items_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    ENCODING 'UTF8'
);

-- 8. Платежи
TRUNCATE TABLE order_payments RESTART IDENTITY CASCADE;

COPY order_payments (
    order_id,
    payment_sequential,
    payment_type,
    payment_installments,
    payment_value
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_order_payments_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    ENCODING 'UTF8'
);

-- 9. Отзывы
TRUNCATE TABLE order_reviews RESTART IDENTITY CASCADE;

COPY order_reviews (
    review_id,
    order_id,
    review_score,
    review_comment_title,
    review_comment_message,
    review_creation_date,
    review_answer_timestamp
)
FROM 'D:/Python/Olist_postgresql/data/raw/olist_order_reviews_dataset.csv'
WITH (
    FORMAT csv,
    HEADER true,
    DELIMITER ',',
    NULL '',
    QUOTE '"',
    ENCODING 'UTF8'
);

-- =============================================================================
-- Проверка количества строк
-- =============================================================================

SELECT 'geolocation' AS таблица, COUNT(*) AS строк FROM geolocation
UNION ALL
SELECT 'product_category_translation', COUNT(*) FROM product_category_translation
UNION ALL
SELECT 'customers', COUNT(*) FROM customers
UNION ALL
SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL
SELECT 'products', COUNT(*) FROM products
UNION ALL
SELECT 'orders', COUNT(*) FROM orders
UNION ALL
SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL
SELECT 'order_payments', COUNT(*) FROM order_payments
UNION ALL
SELECT 'order_reviews', COUNT(*) FROM order_reviews
ORDER BY таблица;