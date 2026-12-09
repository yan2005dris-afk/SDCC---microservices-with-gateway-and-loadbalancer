"""Payment persistence ports and PostgreSQL adapter."""

from __future__ import annotations

from contextlib import contextmanager
from datetime import datetime
from threading import Lock
from typing import Protocol

from psycopg.errors import UniqueViolation

from .domain import PaymentRecord


class DuplicateOrderError(Exception):
    """Raised when a payment for the same order number already exists."""


class PaymentRepository(Protocol):
    """Persistence port used by the payment service."""

    def get_by_order_number(self, order_number: str) -> PaymentRecord | None: ...

    def insert(self, record: PaymentRecord) -> PaymentRecord: ...

    def update_status(
        self, order_number: str, status: str, reason: str | None
    ) -> PaymentRecord | None: ...

    def is_processed(self, event_id: str) -> bool:
        """Return True when the event was already processed successfully."""
        ...

    def mark_processed(
        self, event_id: str, event_type: str, correlation_id: str,
        occurred_at: datetime | None = None, aggregate_id: str | None = None,
    ) -> None:
        """Record an event as processed (idempotent)."""
        ...


class PostgresPaymentRepository:
    """PostgreSQL implementation of :class:`PaymentRepository`."""

    def __init__(self, connection, reconnect=None) -> None:
        self._conn = connection
        self._reconnect = reconnect
        self._lock = Lock()

    @contextmanager
    def _cursor(self, *, write=False):
        with self._lock:
            if self._conn.closed and self._reconnect is not None:
                self._conn = self._reconnect()
            try:
                with self._conn.cursor() as cursor:
                    yield cursor
                if write:
                    self._conn.commit()
                else:
                    self._conn.rollback()
            except Exception:
                if not self._conn.closed:
                    self._conn.rollback()
                raise

    def get_by_order_number(self, order_number: str) -> PaymentRecord | None:
        with self._cursor() as cur:
            cur.execute(
                """
                SELECT payment_id, order_number, amount, currency, status, reason,
                       correlation_id, processed_at
                  FROM payments
                 WHERE order_number = %s
                """,
                (order_number,),
            )
            row = cur.fetchone()
        return _to_record(row) if row else None

    def insert(self, record: PaymentRecord) -> PaymentRecord:
        try:
            with self._cursor(write=True) as cur:
                cur.execute(
                    """
                    INSERT INTO payments
                        (payment_id, order_number, amount, currency, status, reason,
                         correlation_id, processed_at)
                    VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                    """,
                    (
                        record.payment_id,
                        record.order_number,
                        record.amount,
                        record.currency,
                        record.status,
                        record.reason,
                        record.correlation_id,
                        record.processed_at,
                    ),
                )
        except UniqueViolation as exc:
            if exc.diag.constraint_name == "payments_order_number_key":
                raise DuplicateOrderError(record.order_number) from exc
            raise
        return record

    def update_status(
        self, order_number: str, status: str, reason: str | None
    ) -> PaymentRecord | None:
        with self._cursor(write=True) as cur:
            cur.execute(
                """
                UPDATE payments
                   SET status = %s, reason = %s, updated_at = CURRENT_TIMESTAMP
                 WHERE order_number = %s
                """,
                (status, reason, order_number),
            )
        return self.get_by_order_number(order_number)

    def is_processed(self, event_id: str) -> bool:
        with self._cursor() as cur:
            cur.execute("SELECT 1 FROM payment_inbox_events WHERE event_id = %s", (event_id,))
            return cur.fetchone() is not None

    def mark_processed(
        self, event_id: str, event_type: str, correlation_id: str,
        occurred_at: datetime | None = None, aggregate_id: str | None = None,
    ) -> None:
        with self._cursor(write=True) as cur:
            cur.execute(
                """
                INSERT INTO payment_inbox_events (event_id, event_type, correlation_id, occurred_at, aggregate_id)
                VALUES (%s, %s, %s, %s, %s)
                ON CONFLICT (event_id) DO NOTHING
                """,
                (event_id, event_type, correlation_id, occurred_at, aggregate_id),
            )


def _to_record(row) -> PaymentRecord:
    return PaymentRecord(
        payment_id=row[0],
        order_number=row[1],
        amount=row[2],
        currency=row[3],
        status=row[4],
        reason=row[5],
        correlation_id=row[6],
        processed_at=row[7],
    )
