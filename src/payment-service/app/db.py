"""Database connection and schema bootstrap for payments_db."""

from __future__ import annotations

from psycopg.conninfo import conninfo_to_dict, make_conninfo

from .config import Settings

SCHEMA_SQL = """
CREATE TABLE IF NOT EXISTS payments (
    payment_id    VARCHAR(64) PRIMARY KEY,
    order_number  VARCHAR(64) UNIQUE NOT NULL,
    amount        NUMERIC(12, 2) NOT NULL,
    currency      VARCHAR(3) NOT NULL DEFAULT 'USD',
    status        VARCHAR(24) NOT NULL,
    reason        VARCHAR(64),
    correlation_id VARCHAR(128) NOT NULL,
    processed_at  TIMESTAMPTZ NOT NULL,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at    TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_payments_status ON payments(status);

CREATE TABLE IF NOT EXISTS payment_inbox_events (
    event_id      VARCHAR(64) PRIMARY KEY,
    event_type    VARCHAR(100) NOT NULL,
    correlation_id VARCHAR(128) NOT NULL,
    occurred_at   TIMESTAMPTZ NULL,
    aggregate_id  VARCHAR(64) NULL,
    processed_at  TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE payment_inbox_events
    ADD COLUMN IF NOT EXISTS occurred_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS aggregate_id VARCHAR(64) NULL;
"""


def _admin_url(db_url: str) -> str:
    params = conninfo_to_dict(db_url)
    params["dbname"] = "postgres"
    return make_conninfo(**params)


def _db_name(db_url: str) -> str:
    return conninfo_to_dict(db_url).get("dbname", "payments_db")


def connect(settings: Settings):
    """Open a connection, creating the database first when it does not exist yet."""
    import psycopg

    try:
        return psycopg.connect(settings.db_url)
    except psycopg.OperationalError:
        with psycopg.connect(_admin_url(settings.db_url), autocommit=True) as admin:
            admin.execute(f'CREATE DATABASE "{_db_name(settings.db_url)}"')
        return psycopg.connect(settings.db_url)


def ensure_schema(connection) -> None:
    with connection.cursor() as cur:
        cur.execute(SCHEMA_SQL)
    connection.commit()
