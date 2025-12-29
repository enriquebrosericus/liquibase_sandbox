-- ============================================================================
-- INIT SCRIPT: Creates 5 schemas with sample tables and data
-- This simulates your existing fleet database structure
-- ============================================================================

-- Create the 5 schemas
CREATE SCHEMA IF NOT EXISTS core;
CREATE SCHEMA IF NOT EXISTS inventory;
CREATE SCHEMA IF NOT EXISTS customers;
CREATE SCHEMA IF NOT EXISTS analytics;
CREATE SCHEMA IF NOT EXISTS audit;

-- ============================================================================
-- CORE SCHEMA - System configuration and reference data
-- ============================================================================
CREATE TABLE core.config (
    id SERIAL PRIMARY KEY,
    key VARCHAR(100) NOT NULL UNIQUE,
    value TEXT,
    description TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE core.lookup_types (
    id SERIAL PRIMARY KEY,
    type_name VARCHAR(50) NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE core.lookup_values (
    id SERIAL PRIMARY KEY,
    type_id INTEGER REFERENCES core.lookup_types(id),
    code VARCHAR(50) NOT NULL,
    display_name VARCHAR(100) NOT NULL,
    sort_order INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE
);

-- Sample data for core
INSERT INTO core.config (key, value, description) VALUES
    ('app.version', '2.5.0', 'Current application version'),
    ('maintenance.mode', 'false', 'System maintenance mode flag'),
    ('max.connections', '100', 'Maximum allowed connections');

INSERT INTO core.lookup_types (type_name, description) VALUES
    ('STATUS', 'General status values'),
    ('PRIORITY', 'Priority levels'),
    ('CATEGORY', 'Item categories');

INSERT INTO core.lookup_values (type_id, code, display_name, sort_order) VALUES
    (1, 'ACTIVE', 'Active', 1),
    (1, 'INACTIVE', 'Inactive', 2),
    (1, 'PENDING', 'Pending', 3),
    (2, 'HIGH', 'High Priority', 1),
    (2, 'MEDIUM', 'Medium Priority', 2),
    (2, 'LOW', 'Low Priority', 3);

-- ============================================================================
-- INVENTORY SCHEMA - Product and stock management
-- ============================================================================
CREATE TABLE inventory.products (
    id SERIAL PRIMARY KEY,
    sku VARCHAR(50) NOT NULL UNIQUE,
    name VARCHAR(200) NOT NULL,
    description TEXT,
    unit_price DECIMAL(10,2),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE inventory.stock_levels (
    id SERIAL PRIMARY KEY,
    product_id INTEGER REFERENCES inventory.products(id),
    warehouse_code VARCHAR(20) NOT NULL,
    quantity INTEGER NOT NULL DEFAULT 0,
    last_updated TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE inventory.suppliers (
    id SERIAL PRIMARY KEY,
    name VARCHAR(200) NOT NULL,
    contact_email VARCHAR(100),
    phone VARCHAR(20),
    is_active BOOLEAN DEFAULT TRUE
);

-- Sample data for inventory
INSERT INTO inventory.products (sku, name, description, unit_price) VALUES
    ('SKU-001', 'Widget A', 'Standard widget', 29.99),
    ('SKU-002', 'Widget B', 'Premium widget', 49.99),
    ('SKU-003', 'Gadget X', 'Multi-purpose gadget', 99.99),
    ('SKU-004', 'Component Y', 'Replacement component', 15.00);

INSERT INTO inventory.stock_levels (product_id, warehouse_code, quantity) VALUES
    (1, 'WH-EAST', 150),
    (1, 'WH-WEST', 200),
    (2, 'WH-EAST', 75),
    (3, 'WH-CENTRAL', 500);

INSERT INTO inventory.suppliers (name, contact_email, phone) VALUES
    ('Acme Corp', 'sales@acme.com', '555-0100'),
    ('Global Parts Inc', 'orders@globalparts.com', '555-0200');

-- ============================================================================
-- CUSTOMERS SCHEMA - Customer and order management
-- ============================================================================
CREATE TABLE customers.accounts (
    id SERIAL PRIMARY KEY,
    account_number VARCHAR(20) NOT NULL UNIQUE,
    company_name VARCHAR(200),
    contact_name VARCHAR(100),
    email VARCHAR(100),
    status VARCHAR(20) DEFAULT 'ACTIVE',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE customers.addresses (
    id SERIAL PRIMARY KEY,
    account_id INTEGER REFERENCES customers.accounts(id),
    address_type VARCHAR(20) NOT NULL,
    street_1 VARCHAR(200),
    street_2 VARCHAR(200),
    city VARCHAR(100),
    state VARCHAR(50),
    postal_code VARCHAR(20),
    country VARCHAR(50) DEFAULT 'USA'
);

CREATE TABLE customers.orders (
    id SERIAL PRIMARY KEY,
    order_number VARCHAR(30) NOT NULL UNIQUE,
    account_id INTEGER REFERENCES customers.accounts(id),
    order_date DATE NOT NULL,
    total_amount DECIMAL(12,2),
    status VARCHAR(20) DEFAULT 'PENDING'
);

-- Sample data for customers
INSERT INTO customers.accounts (account_number, company_name, contact_name, email) VALUES
    ('ACCT-1001', 'Tech Solutions LLC', 'John Smith', 'john@techsolutions.com'),
    ('ACCT-1002', 'Data Systems Inc', 'Jane Doe', 'jane@datasystems.com'),
    ('ACCT-1003', 'Cloud Services Co', 'Bob Wilson', 'bob@cloudservices.com');

INSERT INTO customers.addresses (account_id, address_type, street_1, city, state, postal_code) VALUES
    (1, 'BILLING', '123 Main St', 'Boston', 'MA', '02101'),
    (1, 'SHIPPING', '456 Warehouse Dr', 'Worcester', 'MA', '01601'),
    (2, 'BILLING', '789 Corporate Blvd', 'New York', 'NY', '10001');

INSERT INTO customers.orders (order_number, account_id, order_date, total_amount, status) VALUES
    ('ORD-2024-0001', 1, '2024-01-15', 1499.97, 'COMPLETED'),
    ('ORD-2024-0002', 2, '2024-01-20', 299.94, 'SHIPPED'),
    ('ORD-2024-0003', 1, '2024-02-01', 799.92, 'PENDING');

-- ============================================================================
-- ANALYTICS SCHEMA - Reporting and metrics
-- ============================================================================
CREATE TABLE analytics.daily_metrics (
    id SERIAL PRIMARY KEY,
    metric_date DATE NOT NULL,
    metric_name VARCHAR(100) NOT NULL,
    metric_value DECIMAL(15,4),
    dimensions JSONB,
    UNIQUE(metric_date, metric_name)
);

CREATE TABLE analytics.report_definitions (
    id SERIAL PRIMARY KEY,
    report_name VARCHAR(100) NOT NULL UNIQUE,
    query_template TEXT,
    parameters JSONB,
    is_active BOOLEAN DEFAULT TRUE
);

-- Sample data for analytics
INSERT INTO analytics.daily_metrics (metric_date, metric_name, metric_value, dimensions) VALUES
    ('2024-01-15', 'total_orders', 45, '{"region": "east"}'),
    ('2024-01-15', 'total_revenue', 15750.00, '{"region": "east"}'),
    ('2024-01-16', 'total_orders', 52, '{"region": "east"}'),
    ('2024-01-16', 'total_revenue', 18200.00, '{"region": "east"}');

INSERT INTO analytics.report_definitions (report_name, query_template, is_active) VALUES
    ('Daily Sales Summary', 'SELECT * FROM analytics.daily_metrics WHERE metric_date = :date', TRUE),
    ('Monthly Revenue', 'SELECT SUM(metric_value) FROM analytics.daily_metrics WHERE metric_name = ''total_revenue''', TRUE);

-- ============================================================================
-- AUDIT SCHEMA - Change tracking and logging
-- ============================================================================
CREATE TABLE audit.change_log (
    id BIGSERIAL PRIMARY KEY,
    table_schema VARCHAR(50) NOT NULL,
    table_name VARCHAR(100) NOT NULL,
    operation VARCHAR(10) NOT NULL,
    old_values JSONB,
    new_values JSONB,
    changed_by VARCHAR(100),
    changed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE audit.login_history (
    id BIGSERIAL PRIMARY KEY,
    username VARCHAR(100) NOT NULL,
    login_time TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    ip_address VARCHAR(45),
    success BOOLEAN NOT NULL
);

-- Sample data for audit
INSERT INTO audit.change_log (table_schema, table_name, operation, new_values, changed_by) VALUES
    ('customers', 'accounts', 'INSERT', '{"account_number": "ACCT-1001"}', 'system'),
    ('inventory', 'products', 'INSERT', '{"sku": "SKU-001"}', 'system');

INSERT INTO audit.login_history (username, ip_address, success) VALUES
    ('admin', '192.168.1.100', TRUE),
    ('jsmith', '192.168.1.101', TRUE),
    ('unknown', '10.0.0.50', FALSE);

-- ============================================================================
-- Grant permissions (adjust as needed for your setup)
-- ============================================================================
GRANT USAGE ON SCHEMA core, inventory, customers, analytics, audit TO admin;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA core, inventory, customers, analytics, audit TO admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA core, inventory, customers, analytics, audit TO admin;
