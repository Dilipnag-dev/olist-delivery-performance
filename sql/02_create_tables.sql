/* 02 - Create all tables. Safe to re-run: it drops and rebuilds them (empty). */
USE OlistDelivery;
GO
DROP TABLE IF EXISTS dw.fact_order_item;
DROP TABLE IF EXISTS dw.fact_delivery;
DROP TABLE IF EXISTS dw.dim_customer;
DROP TABLE IF EXISTS dw.dim_seller;
DROP TABLE IF EXISTS dw.dim_product;
DROP TABLE IF EXISTS dw.dim_date;
DROP TABLE IF EXISTS stg.customers;
DROP TABLE IF EXISTS stg.sellers;
DROP TABLE IF EXISTS stg.products;
DROP TABLE IF EXISTS stg.orders;
DROP TABLE IF EXISTS stg.order_items;
DROP TABLE IF EXISTS stg.reviews;
DROP TABLE IF EXISTS etl.load_log;
GO
/* ---------- staging: loaded by Python ---------- */
CREATE TABLE stg.customers (
    customer_id CHAR(32) NOT NULL, customer_unique_id CHAR(32) NOT NULL,
    zip_prefix CHAR(5) NOT NULL, city NVARCHAR(60) NOT NULL, state CHAR(2) NOT NULL,
    state_name VARCHAR(30) NOT NULL, region VARCHAR(15) NOT NULL, lat FLOAT NULL, lng FLOAT NULL);
CREATE TABLE stg.sellers (
    seller_id CHAR(32) NOT NULL, zip_prefix CHAR(5) NOT NULL, city NVARCHAR(60) NOT NULL,
    state CHAR(2) NOT NULL, state_name VARCHAR(30) NOT NULL, region VARCHAR(15) NOT NULL,
    lat FLOAT NULL, lng FLOAT NULL);
CREATE TABLE stg.products (
    product_id CHAR(32) NOT NULL, category VARCHAR(60) NOT NULL, weight_g FLOAT NULL);
CREATE TABLE stg.orders (
    order_id CHAR(32) NOT NULL, customer_id CHAR(32) NOT NULL, status VARCHAR(20) NOT NULL,
    purchased_at DATETIME2(0) NOT NULL, approved_at DATETIME2(0) NULL,
    handed_to_carrier_at DATETIME2(0) NULL, delivered_at DATETIME2(0) NULL,
    promised_date DATETIME2(0) NOT NULL);
CREATE TABLE stg.order_items (
    order_id CHAR(32) NOT NULL, order_item_id INT NOT NULL, product_id CHAR(32) NOT NULL,
    seller_id CHAR(32) NOT NULL, dispatch_deadline DATETIME2(0) NOT NULL,
    price DECIMAL(10,2) NOT NULL, freight_value DECIMAL(10,2) NOT NULL);
CREATE TABLE stg.reviews (
    order_id CHAR(32) NOT NULL, review_score INT NOT NULL, answered_at DATETIME2(0) NOT NULL);
GO
/* ---------- warehouse: star schema ---------- */
CREATE TABLE dw.dim_date (
    full_date DATE NOT NULL CONSTRAINT pk_dim_date PRIMARY KEY,
    year_no INT NOT NULL, quarter_no INT NOT NULL, month_no INT NOT NULL,
    month_name VARCHAR(10) NOT NULL, month_start DATE NOT NULL, weekday_name VARCHAR(10) NOT NULL);
CREATE TABLE dw.dim_customer (
    customer_key INT NOT NULL CONSTRAINT pk_dim_customer PRIMARY KEY,
    customer_id CHAR(32) NOT NULL CONSTRAINT uq_dim_customer UNIQUE,
    customer_unique_id CHAR(32) NOT NULL, city NVARCHAR(60) NOT NULL, state CHAR(2) NOT NULL,
    state_name VARCHAR(30) NOT NULL, region VARCHAR(15) NOT NULL, lat FLOAT NULL, lng FLOAT NULL);
CREATE TABLE dw.dim_seller (
    seller_key INT NOT NULL CONSTRAINT pk_dim_seller PRIMARY KEY,
    seller_id CHAR(32) NOT NULL CONSTRAINT uq_dim_seller UNIQUE,
    seller_code CHAR(8) NOT NULL, city NVARCHAR(60) NOT NULL, state CHAR(2) NOT NULL,
    state_name VARCHAR(30) NOT NULL, region VARCHAR(15) NOT NULL, lat FLOAT NULL, lng FLOAT NULL);
CREATE TABLE dw.dim_product (
    product_key INT NOT NULL CONSTRAINT pk_dim_product PRIMARY KEY,
    product_id CHAR(32) NOT NULL CONSTRAINT uq_dim_product UNIQUE,
    category VARCHAR(60) NOT NULL, weight_g FLOAT NULL);
/* Grain: one row per order LINE */
CREATE TABLE dw.fact_order_item (
    order_id CHAR(32) NOT NULL, order_item_id INT NOT NULL,
    product_key INT NOT NULL CONSTRAINT fk_item_product REFERENCES dw.dim_product(product_key),
    seller_key INT NOT NULL CONSTRAINT fk_item_seller REFERENCES dw.dim_seller(seller_key),
    order_date DATE NOT NULL CONSTRAINT fk_item_date REFERENCES dw.dim_date(full_date),
    price DECIMAL(10,2) NOT NULL, freight_value DECIMAL(10,2) NOT NULL,
    CONSTRAINT pk_fact_order_item PRIMARY KEY (order_id, order_item_id));
/* Grain: one row per DELIVERED order */
CREATE TABLE dw.fact_delivery (
    order_id CHAR(32) NOT NULL CONSTRAINT pk_fact_delivery PRIMARY KEY,
    order_date DATE NOT NULL CONSTRAINT fk_delivery_date REFERENCES dw.dim_date(full_date),
    customer_key INT NOT NULL CONSTRAINT fk_delivery_customer REFERENCES dw.dim_customer(customer_key),
    seller_key INT NOT NULL CONSTRAINT fk_delivery_seller REFERENCES dw.dim_seller(seller_key),
    product_key INT NOT NULL CONSTRAINT fk_delivery_product REFERENCES dw.dim_product(product_key),
    item_count INT NOT NULL, seller_count INT NOT NULL,
    product_value DECIMAL(12,2) NOT NULL, freight_value DECIMAL(12,2) NOT NULL,
    distance_km FLOAT NULL,
    total_days FLOAT NOT NULL, promised_days INT NOT NULL,
    approval_days FLOAT NULL, seller_days FLOAT NULL, transit_days FLOAT NULL,
    delay_days INT NOT NULL, is_late INT NOT NULL,
    seller_overrun_days INT NULL, delay_cause VARCHAR(10) NOT NULL, review_score INT NULL);
CREATE INDEX ix_delivery_date   ON dw.fact_delivery (order_date)  INCLUDE (is_late);
CREATE INDEX ix_delivery_seller ON dw.fact_delivery (seller_key)  INCLUDE (is_late, delay_cause, product_value);
GO
CREATE TABLE etl.load_log (
    log_id INT IDENTITY(1,1) CONSTRAINT pk_load_log PRIMARY KEY, batch_id INT NOT NULL,
    table_name VARCHAR(50) NOT NULL, row_count INT NOT NULL,
    loaded_at DATETIME2(0) NOT NULL CONSTRAINT df_load_log DEFAULT SYSDATETIME());
GO
