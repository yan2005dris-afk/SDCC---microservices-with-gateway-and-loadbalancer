"""Payment persistence ports and PostgreSQL adapter."""

from __future__ import annotations

from typing import Protocol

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

    def mark_processed(self, event_id: str, event_type: str, correlation_id: str) -> None:
        """Record an event as processed (idempotent)."""
        ...


class PostgresPaymentRepository:
    """PostgreSQL implementation of :class:`PaymentRepository`."""

    def __init__(self, connection) -> None:
        self._conn = connection

    def get_by_order_number(self, order_number: str) -> PaymentRecord | None:
        with self._conn.cursor() as cur:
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
        with self._conn.cursor() as cur:
            try:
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
            except Exception as exc:  # psycopg.errors.UniqueViolation without hard dependency
                self._conn.rollback()
                if "unique" in str(exc).lower() or "duplicate" in str(exc).lower():
                    raise DuplicateOrderError(record.order_number) from exc
                raise
        self._conn.commit()
        return record

    def update_status(
        self, order_number: str, status: str, reason: str | None
    ) -> PaymentRecord | None:
        with self._conn.cursor() as cur:
            cur.execute(
                """
                UPDATE payments
                   SET status = %s, reason = %s, updated_at = CURRENT_TIMESTAMP
                 WHERE order_number = %s
                """,
                (status, reason, order_number),
            )
        self._conn.commit()
        return self.get_by_order_number(order_number)

    def is_processed(self, event_id: str) -> bool:
        with self._conn.cursor() as cur:
            cur.execute("SELECT 1 FROM payment_inbox_events WHERE event_id = %s", (event_id,))
            return cur.fetchone() is not None

    def mark_processed(self, event_id: str, event_type: str, correlation_id: str) -> None:
        with self._conn.cursor() as cur:
            cur.execute(
                """
                INSERT INTO payment_inbox_events (event_id, event_type, correlation_id)
                VALUES (%s, %s, %s)
                ON CONFLICT (event_id) DO NOTHING
                """,
                (event_id, event_type, correlation_id),
            )
        self._conn.commit()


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
