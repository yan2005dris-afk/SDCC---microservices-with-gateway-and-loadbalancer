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

CREATE TABLE IF NOT EXISTS fulfillment_outbox_events (
    event_id VARCHAR(64) PRIMARY KEY,
    fulfillment_id VARCHAR(64) UNIQUE NOT NULL REFERENCES fulfillments(fulfillment_id),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP,
    published_at TIMESTAMP WITH TIME ZONE
);

CREATE INDEX IF NOT EXISTS idx_fulfillment_outbox_pending
ON fulfillment_outbox_events(created_at) WHERE published_at IS NULL;