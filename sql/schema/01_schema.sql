-- =============================================================================
-- Olist Brazilian E-commerce — PostgreSQL 15+
-- Схема: таблицы, ограничения, индексы
-- =============================================================================

-- Пересоздаём схему с нуля для чистой установки
DROP SCHEMA IF EXISTS olist CASCADE;
CREATE SCHEMA olist;
SET search_path TO olist;

-- =============================================================================
-- ТАБЛИЦЫ-СПРАВОЧНИКИ (DIMENSION TABLES)
-- =============================================================================

CREATE TABLE geolocation (
    zip_code_prefix  CHAR(5)        NOT NULL,
    lat              NUMERIC(10, 7) NOT NULL,
    lng              NUMERIC(10, 7) NOT NULL,
    city             VARCHAR(100)   NOT NULL,
    state            CHAR(2)        NOT NULL
);

COMMENT ON TABLE geolocation IS 'Бразильские почтовые индексы с координатами lat/lng';

CREATE INDEX idx_geo_zip ON geolocation(zip_code_prefix);
CREATE INDEX idx_geo_state ON geolocation(state);

CREATE TABLE product_category_translation (
    category_name_portuguese VARCHAR(100) NOT NULL,
    category_name_english    VARCHAR(100) NOT NULL,
    CONSTRAINT pk_category_translation PRIMARY KEY (category_name_portuguese)
);

COMMENT ON TABLE product_category_translation IS 'Перевод названий категорий товаров: португальский → английский';

CREATE TABLE customers (
    customer_id              CHAR(32)     NOT NULL,
    customer_unique_id       CHAR(32)     NOT NULL,
    customer_zip_code_prefix CHAR(5)      NOT NULL,
    customer_city            VARCHAR(100) NOT NULL,
    customer_state           CHAR(2)      NOT NULL,
    CONSTRAINT pk_customers PRIMARY KEY (customer_id)
);

COMMENT ON TABLE customers IS 'Реестр покупателей; customer_unique_id объединяет повторные покупки одного человека';

CREATE INDEX idx_customers_unique_id ON customers(customer_unique_id);
CREATE INDEX idx_customers_zip ON customers(customer_zip_code_prefix);
CREATE INDEX idx_customers_state ON customers(customer_state);

CREATE TABLE sellers (
    seller_id              CHAR(32)     NOT NULL,
    seller_zip_code_prefix CHAR(5)      NOT NULL,
    seller_city            VARCHAR(100) NOT NULL,
    seller_state           CHAR(2)      NOT NULL,
    CONSTRAINT pk_sellers PRIMARY KEY (seller_id)
);

COMMENT ON TABLE sellers IS 'Реестр продавцов';

CREATE INDEX idx_sellers_zip ON sellers(seller_zip_code_prefix);
CREATE INDEX idx_sellers_state ON sellers(seller_state);

CREATE TABLE products (
    product_id                 CHAR(32)     NOT NULL,
    product_category_name      VARCHAR(100),
    product_name_length        SMALLINT,
    product_description_length INTEGER,
    product_photos_qty         SMALLINT,
    product_weight_g           INTEGER,
    product_length_cm          SMALLINT,
    product_height_cm          SMALLINT,
    product_width_cm           SMALLINT,
    CONSTRAINT pk_products PRIMARY KEY (product_id),
    CONSTRAINT fk_products_category
        FOREIGN KEY (product_category_name)
        REFERENCES product_category_translation(category_name_portuguese)
        ON DELETE SET NULL
);

COMMENT ON TABLE products IS 'Каталог товаров с физическими характеристиками';

CREATE INDEX idx_products_category ON products(product_category_name);

CREATE TABLE orders (
    order_id                      CHAR(32)    NOT NULL,
    customer_id                   CHAR(32)    NOT NULL,
    order_status                  VARCHAR(20) NOT NULL,
    order_purchase_timestamp      TIMESTAMP   NOT NULL,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP   NOT NULL,
    CONSTRAINT pk_orders PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id)
        REFERENCES customers(customer_id)
        ON DELETE RESTRICT,
    CONSTRAINT chk_order_status CHECK (
        order_status IN (
            'approved','canceled','created','delivered',
            'invoiced','processing','shipped','unavailable'
        )
    )
);

COMMENT ON TABLE orders IS 'Основная таблица заказов; одна строка = один заказ';

CREATE INDEX idx_orders_customer ON orders(customer_id);
CREATE INDEX idx_orders_status ON orders(order_status);
CREATE INDEX idx_orders_purchase_ts ON orders(order_purchase_timestamp);
CREATE INDEX idx_orders_purchase_month ON orders(DATE_TRUNC('month', order_purchase_timestamp));

CREATE TABLE order_items (
    order_id            CHAR(32)       NOT NULL,
    order_item_id       SMALLINT       NOT NULL,
    product_id          CHAR(32)       NOT NULL,
    seller_id           CHAR(32)       NOT NULL,
    shipping_limit_date TIMESTAMP      NOT NULL,
    price               NUMERIC(10, 2) NOT NULL,
    freight_value       NUMERIC(10, 2) NOT NULL,
    CONSTRAINT pk_order_items PRIMARY KEY (order_id, order_item_id),
    CONSTRAINT fk_order_items_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    CONSTRAINT fk_order_items_product
        FOREIGN KEY (product_id) REFERENCES products(product_id) ON DELETE RESTRICT,
    CONSTRAINT fk_order_items_seller
        FOREIGN KEY (seller_id) REFERENCES sellers(seller_id) ON DELETE RESTRICT,
    CONSTRAINT chk_price_positive CHECK (price >= 0),
    CONSTRAINT chk_freight_positive CHECK (freight_value >= 0)
);

COMMENT ON TABLE order_items IS 'Позиции заказа: одна строка = один товар в одном заказе';

CREATE INDEX idx_order_items_product ON order_items(product_id);
CREATE INDEX idx_order_items_seller ON order_items(seller_id);

CREATE TABLE order_payments (
    order_id             CHAR(32)       NOT NULL,
    payment_sequential   SMALLINT       NOT NULL,
    payment_type         VARCHAR(20)    NOT NULL,
    payment_installments SMALLINT       NOT NULL,
    payment_value        NUMERIC(10, 2) NOT NULL,
    CONSTRAINT pk_order_payments PRIMARY KEY (order_id, payment_sequential),
    CONSTRAINT fk_order_payments_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    CONSTRAINT chk_payment_type CHECK (
        payment_type IN ('boleto','credit_card','debit_card','not_defined','voucher')
    ),
    CONSTRAINT chk_payment_value_positive CHECK (payment_value >= 0)
);

COMMENT ON TABLE order_payments IS 'Платежи по заказам; один заказ может оплачиваться несколькими способами';

CREATE INDEX idx_payments_type ON order_payments(payment_type);

CREATE TABLE order_reviews (
    review_id               CHAR(32)  NOT NULL,
    order_id                CHAR(32)  NOT NULL,
    review_score            SMALLINT  NOT NULL,
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP NOT NULL,
    review_answer_timestamp TIMESTAMP,
    CONSTRAINT pk_order_reviews PRIMARY KEY (review_id, order_id),
    CONSTRAINT fk_order_reviews_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    CONSTRAINT chk_review_score CHECK (review_score BETWEEN 1 AND 5)
);

COMMENT ON TABLE order_reviews IS 'Отзывы покупателей; оценка review_score от 1 до 5 звёзд';

CREATE INDEX idx_reviews_order ON order_reviews(order_id);
CREATE INDEX idx_reviews_score ON order_reviews(review_score);