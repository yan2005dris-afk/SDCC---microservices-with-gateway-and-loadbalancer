"""Retry decisions and confirmed republication for payment deliveries."""

from __future__ import annotations

from dataclasses import dataclass
from decimal import InvalidOperation
from typing import Literal

import pika
from psycopg import DataError, IntegrityError

from .envelope import EnvelopeError

RETRY_COUNT_HEADER = "x-retry-count"
LAST_ERROR_HEADER = "x-last-error"


class PermanentEventError(Exception):
    """The event cannot succeed on a subsequent attempt."""


def retry_count(properties) -> int:
    value = (getattr(properties, "headers", None) or {}).get(RETRY_COUNT_HEADER)
    if not isinstance(value, (int, str)) or isinstance(value, bool):
        return 0
    try:
        return max(0, int(value))
    except ValueError:
        return 0


def is_transient(exc: BaseException) -> bool:
    return not isinstance(
        exc, (PermanentEventError, EnvelopeError, KeyError, ValueError, TypeError,
              InvalidOperation, DataError, IntegrityError)
    )


@dataclass(frozen=True)
class RetryPolicy:
    max_retries: int
    exchange: str

    def decide(self, exc: BaseException, current_count: int) -> Literal["retry", "dead_letter"]:
        if current_count < self.max_retries and is_transient(exc):
            return "retry"
        return "dead_letter"


def republish_for_retry(channel, exchange, source_queue, body, properties, next_count, error) -> None:
    headers = dict(getattr(properties, "headers", None) or {})
    headers[RETRY_COUNT_HEADER] = next_count
    headers[LAST_ERROR_HEADER] = str(error)[:256]
    channel.basic_publish(
        exchange=exchange,
        routing_key=source_queue,
        body=body,
        mandatory=True,
        properties=pika.BasicProperties(
            content_type=getattr(properties, "content_type", None),
            correlation_id=getattr(properties, "correlation_id", None),
            message_id=getattr(properties, "message_id", None),
            timestamp=getattr(properties, "timestamp", None),
            headers=headers,
            delivery_mode=2,
        ),
    )
