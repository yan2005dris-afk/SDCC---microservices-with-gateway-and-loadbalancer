-- Run on initialized databases with psql -v ON_ERROR_STOP=1.
\c order_db
ALTER TABLE inbox_processed_events
    ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS aggregate_id VARCHAR(64) NULL;

\c payments_db
ALTER TABLE IF EXISTS payment_inbox_events
    ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS aggregate_id VARCHAR(64) NULL;

\c fulfillment_db
ALTER TABLE fulfillment_inbox_events
    ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS aggregate_id VARCHAR(64) NULL;
