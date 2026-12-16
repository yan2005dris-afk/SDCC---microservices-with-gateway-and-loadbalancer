-- Inicialización de bases de datos para microservicios
-- NOTA (volúmenes ya existentes): este script solo se ejecuta al crear el volumen
-- de datos. Si ya tienes pg_primary_data en marcha, crea a mano las bases nuevas:
--   docker compose exec -T postgres-primary sh -lc \
--     'psql -U "$POSTGRES_USER" -d postgres -c "CREATE DATABASE auth_db;"'
CREATE DATABASE orders_db;
CREATE DATABASE inventory_db;
CREATE DATABASE fulfillment_db;
CREATE DATABASE payments_db;
CREATE DATABASE auth_db;

-- Conexión a orders_db para crear el esquema de pedidos
\c orders_db

CREATE TABLE IF NOT EXISTS orders (
    id BIGSERIAL PRIMARY KEY,
    order_number VARCHAR(64) UNIQUE NOT NULL,
    customer_name VARCHAR(150) NOT NULL,
    customer_email VARCHAR(150) NOT NULL,
    total_amount NUMERIC(12, 2) NOT NULL DEFAULT 0.00,
    status VARCHAR(30) NOT NULL DEFAULT 'PENDING',
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS order_items (
    id BIGSERIAL PRIMARY KEY,
    order_id BIGINT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    product_code VARCHAR(50) NOT NULL,
    product_name VARCHAR(150) NOT NULL,
    quantity INT NOT NULL CHECK (quantity > 0),
    unit_price NUMERIC(10, 2) NOT NULL CHECK (unit_price >= 0),
    subtotal NUMERIC(12, 2) NOT NULL
);

CREATE TABLE IF NOT EXISTS order_audit_logs (
    id BIGSERIAL PRIMARY KEY,
    order_id BIGINT REFERENCES orders(id) ON DELETE SET NULL,
    operation_type VARCHAR(30) NOT NULL,
    instance_id VARCHAR(100) NOT NULL,
    db_node VARCHAR(30) NOT NULL,
    logged_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_customer_email ON orders(customer_email);
CREATE INDEX IF NOT EXISTS idx_order_items_order_id ON order_items(order_id);

-- Estado persistido de Saga de pedidos (order-service es propietario)
CREATE TABLE IF NOT EXISTS order_sagas (
    id BIGSERIAL PRIMARY KEY,
    order_number VARCHAR(64) UNIQUE NOT NULL,
    status VARCHAR(40) NOT NULL,
    current_step VARCHAR(64) NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    failure_reason TEXT,
    version BIGINT NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_order_sagas_status ON order_sagas(status);

-- Historial de transiciones de Saga: fuente del panel de monitoreo y del stream SSE.
CREATE TABLE IF NOT EXISTS order_saga_transitions (
    id BIGSERIAL PRIMARY KEY,
    order_number VARCHAR(64) NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    status VARCHAR(40) NOT NULL,
    current_step VARCHAR(64) NOT NULL,
    failure_reason TEXT,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_order_saga_transitions_correlation
ON order_saga_transitions(correlation_id, id);

CREATE INDEX IF NOT EXISTS idx_order_saga_transitions_order
ON order_saga_transitions(order_number, id);

-- Outbox transaccional: eventos pendientes de publicación a RabbitMQ
CREATE TABLE IF NOT EXISTS outbox_events (
    id BIGSERIAL PRIMARY KEY,
    event_id VARCHAR(64) UNIQUE NOT NULL,
    aggregate_type VARCHAR(64) NOT NULL,
    aggregate_id VARCHAR(64) NOT NULL,
    event_type VARCHAR(100) NOT NULL,
    event_version VARCHAR(16) NOT NULL DEFAULT 'v1',
    routing_key VARCHAR(120) NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    payload TEXT NOT NULL,
    status VARCHAR(24) NOT NULL DEFAULT 'PENDING',
    retry_count INT NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    published_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_outbox_events_status_created ON outbox_events(status, created_at);

-- Inbox idempotente: registro único de eventId procesados
CREATE TABLE IF NOT EXISTS inbox_processed_events (
    id BIGSERIAL PRIMARY KEY,
    event_id VARCHAR(64) UNIQUE NOT NULL,
    event_type VARCHAR(100) NOT NULL,
    consumer_name VARCHAR(80) NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    occurred_at TIMESTAMPTZ NULL,
    aggregate_id VARCHAR(64) NULL,
    processed_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Conexión a inventory_db para crear el esquema de inventario
\c inventory_db

CREATE TABLE IF NOT EXISTS inventory_products (
    id BIGSERIAL PRIMARY KEY,
    product_code VARCHAR(50) UNIQUE NOT NULL,
    name VARCHAR(150) NOT NULL,
    description TEXT,
    stock INT NOT NULL DEFAULT 0 CHECK (stock >= 0),
    reserved_stock INT NOT NULL DEFAULT 0 CHECK (reserved_stock >= 0),
    unit_price NUMERIC(10, 2) NOT NULL CHECK (unit_price > 0),
    version BIGINT NOT NULL DEFAULT 0,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS stock_movement_history (
    id BIGSERIAL PRIMARY KEY,
    product_code VARCHAR(50) NOT NULL,
    movement_type VARCHAR(30) NOT NULL,
    quantity INT NOT NULL,
    reference_order_number VARCHAR(64),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_stock_movement_order_product_type
ON stock_movement_history(reference_order_number, movement_type, product_code)
WHERE reference_order_number IS NOT NULL;

-- Consulta de movimientos por producto (historial y auditoría de stock).
CREATE INDEX IF NOT EXISTS idx_stock_movement_product_code
ON stock_movement_history(product_code);

-- Seed data inicial para inventario
INSERT INTO inventory_products (product_code, name, description, stock, reserved_stock, unit_price, version)
VALUES 
('PROD-001', 'Laptop Dell XPS 15', 'Intel Core i9, 32GB RAM, 1TB SSD', 50, 0, 1899.99, 0),
('PROD-002', 'Monitor UltraWide 34"', 'LG Curved IPS 144Hz 1ms', 30, 0, 499.50, 0),
('PROD-003', 'Teclado Mecánico RGB', 'Switches Cherry MX Blue, Wireless', 100, 0, 89.90, 0),
('PROD-004', 'Mouse Ergonómico Inalámbrico', 'Sensor óptico 16000 DPI', 75, 0, 59.99, 0),
('PROD-005', 'Auriculares Noise Cancelling', 'Cancelación activa de ruido Bluetooth', 40, 0, 199.00, 0)
ON CONFLICT (product_code) DO NOTHING;

-- Conexión a fulfillment_db para persistir preparaciones e inbox idempotente
\c fulfillment_db

CREATE TABLE IF NOT EXISTS fulfillments (
    fulfillment_id VARCHAR(64) PRIMARY KEY,
    order_number VARCHAR(64) UNIQUE NOT NULL,
    status VARCHAR(30) NOT NULL,
    message TEXT NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_fulfillments_status ON fulfillments(status);

CREATE TABLE IF NOT EXISTS fulfillment_inbox_events (
    event_id VARCHAR(64) PRIMARY KEY,
    event_type VARCHAR(100) NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    processed_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE fulfillment_inbox_events
    ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS aggregate_id VARCHAR(64) NULL;

CREATE TABLE IF NOT EXISTS fulfillment_outbox_events (
    event_id VARCHAR(64) PRIMARY KEY,
    fulfillment_id VARCHAR(64) UNIQUE NOT NULL REFERENCES fulfillments(fulfillment_id),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    published_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_fulfillment_outbox_pending
ON fulfillment_outbox_events(created_at) WHERE published_at IS NULL;

-- Conexión a auth_db para el esquema de usuarios de auth-service
\c auth_db

CREATE TABLE IF NOT EXISTS users (
    id BIGSERIAL PRIMARY KEY,
    email VARCHAR(160) UNIQUE NOT NULL,
    password_hash VARCHAR(100) NOT NULL,
    display_name VARCHAR(120) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);
