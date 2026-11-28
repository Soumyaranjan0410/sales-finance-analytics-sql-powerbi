/* ============================================================================
   01_create_schema.sql
   Staging tables + star schema DDL.

   Written for SQLite (executed from Python) but kept close to ANSI SQL.
   T-SQL (SQL Server / Azure SQL) equivalents are noted inline as "T-SQL:".
   See docs/SQL_DIALECT_NOTES.md for the full list.
   ============================================================================ */

-- Drop in dependency order (facts before dimensions).
-- T-SQL: DROP TABLE IF EXISTS works the same on SQL Server 2016+.
DROP TABLE IF EXISTS fact_sales;
DROP TABLE IF EXISTS fact_budget;
DROP TABLE IF EXISTS dim_customer;
DROP TABLE IF EXISTS dim_product;
DROP TABLE IF EXISTS dim_region;
DROP TABLE IF EXISTS dim_date;
DROP TABLE IF EXISTS stg_orders;
DROP TABLE IF EXISTS stg_products;
DROP TABLE IF EXISTS stg_customers;
DROP TABLE IF EXISTS stg_regions;
DROP TABLE IF EXISTS stg_budget;

/* ---------------------------------------------------------------------------
   Staging: raw CSV extracts land here as-is (all text-ish, no constraints).
   T-SQL: typically a separate [stg] schema, loaded with BULK INSERT / ADF.
   --------------------------------------------------------------------------- */
CREATE TABLE stg_regions (
    region_code   VARCHAR(10),
    territory     VARCHAR(50),
    region        VARCHAR(20)
);

CREATE TABLE stg_products (
    product_code  VARCHAR(10),
    product_name  VARCHAR(100),
    category      VARCHAR(50),
    subcategory   VARCHAR(50),
    brand         VARCHAR(50),
    list_price    DECIMAL(10, 2),
    standard_cost DECIMAL(10, 2)
);

CREATE TABLE stg_customers (
    customer_code VARCHAR(10),
    customer_name VARCHAR(100),
    segment       VARCHAR(30),
    region_code   VARCHAR(10)
);

CREATE TABLE stg_orders (
    order_id      VARCHAR(12),
    order_line    INTEGER,
    order_date    VARCHAR(10),          -- ISO 'YYYY-MM-DD' text in the extract
    ship_date     VARCHAR(10),
    customer_code VARCHAR(10),
    product_code  VARCHAR(10),
    quantity      INTEGER,
    unit_price    DECIMAL(10, 2),
    unit_cost     DECIMAL(10, 2),
    discount_pct  DECIMAL(5, 4)         -- may be blank (NULL) in the source
);

CREATE TABLE stg_budget (
    budget_month        VARCHAR(7),     -- 'YYYY-MM'
    region_code         VARCHAR(10),
    category            VARCHAR(50),
    budget_net_sales    DECIMAL(14, 2),
    budget_gross_margin DECIMAL(14, 2)
);

/* ---------------------------------------------------------------------------
   Dimensions
   Surrogate keys: SQLite "INTEGER PRIMARY KEY" auto-assigns rowids.
   T-SQL: <key> INT IDENTITY(1,1) PRIMARY KEY
   --------------------------------------------------------------------------- */
CREATE TABLE dim_date (
    date_key         INTEGER     PRIMARY KEY,    -- smart key yyyymmdd
    full_date        DATE        NOT NULL UNIQUE,
    year             INTEGER     NOT NULL,
    quarter          INTEGER     NOT NULL,
    quarter_label    VARCHAR(2)  NOT NULL,       -- 'Q1'
    month            INTEGER     NOT NULL,
    month_name       VARCHAR(9)  NOT NULL,
    month_short      CHAR(3)     NOT NULL,
    year_month       CHAR(7)     NOT NULL,       -- '2025-03'
    month_start_date DATE        NOT NULL,
    day_of_month     INTEGER     NOT NULL,
    day_of_week      INTEGER     NOT NULL,       -- ISO: 1 = Monday .. 7 = Sunday
    day_name         VARCHAR(9)  NOT NULL,
    is_weekend       INTEGER     NOT NULL,       -- T-SQL: BIT
    fiscal_year      INTEGER     NOT NULL,       -- FY runs Apr..Mar, named by end year
    fiscal_quarter   INTEGER     NOT NULL
);

CREATE TABLE dim_region (
    region_key   INTEGER      PRIMARY KEY,
    region_code  VARCHAR(10)  NOT NULL UNIQUE,
    territory    VARCHAR(50)  NOT NULL,
    region       VARCHAR(20)  NOT NULL
);

CREATE TABLE dim_product (
    product_key   INTEGER        PRIMARY KEY,
    product_code  VARCHAR(10)    NOT NULL UNIQUE,
    product_name  VARCHAR(100)   NOT NULL,
    category      VARCHAR(50)    NOT NULL,
    subcategory   VARCHAR(50)    NOT NULL,
    brand         VARCHAR(50)    NOT NULL,
    list_price    DECIMAL(10, 2) NOT NULL,
    standard_cost DECIMAL(10, 2) NOT NULL
);

CREATE TABLE dim_customer (
    customer_key    INTEGER      PRIMARY KEY,
    customer_code   VARCHAR(10)  NOT NULL UNIQUE,
    customer_name   VARCHAR(100) NOT NULL,
    segment         VARCHAR(30)  NOT NULL,
    home_region_key INTEGER      NOT NULL REFERENCES dim_region (region_key)
);

/* ---------------------------------------------------------------------------
   Facts
   fact_sales  grain: one row per order line.
   fact_budget grain: one row per month x territory x product category.
               date_key points at the first day of the month.
   --------------------------------------------------------------------------- */
CREATE TABLE fact_sales (
    sales_key       INTEGER        PRIMARY KEY,
    order_id        VARCHAR(12)    NOT NULL,
    order_line      INTEGER        NOT NULL,
    date_key        INTEGER        NOT NULL REFERENCES dim_date (date_key),     -- order date
    ship_date_key   INTEGER        NOT NULL REFERENCES dim_date (date_key),     -- role-playing date
    product_key     INTEGER        NOT NULL REFERENCES dim_product (product_key),
    customer_key    INTEGER        NOT NULL REFERENCES dim_customer (customer_key),
    region_key      INTEGER        NOT NULL REFERENCES dim_region (region_key),
    quantity        INTEGER        NOT NULL,
    unit_price      DECIMAL(10, 2) NOT NULL,
    unit_cost       DECIMAL(10, 2) NOT NULL,
    discount_pct    DECIMAL(5, 4)  NOT NULL,
    gross_sales     DECIMAL(14, 2) NOT NULL,
    discount_amount DECIMAL(14, 2) NOT NULL,
    net_sales       DECIMAL(14, 2) NOT NULL,
    cogs            DECIMAL(14, 2) NOT NULL,
    gross_margin    DECIMAL(14, 2) NOT NULL,
    UNIQUE (order_id, order_line)
);

CREATE TABLE fact_budget (
    budget_key          INTEGER        PRIMARY KEY,
    date_key            INTEGER        NOT NULL REFERENCES dim_date (date_key),
    region_key          INTEGER        NOT NULL REFERENCES dim_region (region_key),
    category            VARCHAR(50)    NOT NULL,
    budget_net_sales    DECIMAL(14, 2) NOT NULL,
    budget_gross_margin DECIMAL(14, 2) NOT NULL,
    UNIQUE (date_key, region_key, category)
);

-- Helpful indexes for the analysis queries.
-- T-SQL: consider a clustered columnstore index on large fact tables instead.
CREATE INDEX ix_fact_sales_date     ON fact_sales (date_key);
CREATE INDEX ix_fact_sales_product  ON fact_sales (product_key);
CREATE INDEX ix_fact_sales_customer ON fact_sales (customer_key);
CREATE INDEX ix_fact_sales_region   ON fact_sales (region_key);
CREATE INDEX ix_fact_budget_date    ON fact_budget (date_key);
