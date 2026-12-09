ALTER TABLE fulfillment_inbox_events
    ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS aggregate_id VARCHAR(64) NULL;
