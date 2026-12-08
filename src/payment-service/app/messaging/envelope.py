"""Business event envelope (contract shared with order-service)."""

from __future__ import annotations

import json
from datetime import datetime, timezone
from uuid import uuid4

REQUIRED_FIELDS = (
    "eventId",
    "eventType",
    "eventVersion",
    "occurredAt",
    "correlationId",
    "aggregateId",
    "producer",
    "payload",
)

# eventType -> routing key
ROUTING_KEYS = {
    "order.payment.authorized": "order.payment.authorized.v1",
    "order.payment.rejected": "order.payment.rejected.v1",
}


class EnvelopeError(ValueError):
    """Raised when a message does not match the business envelope contract."""


def _iso_z(moment: datetime) -> str:
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=timezone.utc)
    return moment.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")


def parse_envelope(raw: bytes | str) -> dict:
    if isinstance(raw, bytes):
        raw = raw.decode("utf-8")
    try:
        data = json.loads(raw)
    except json.JSONDecodeError as exc:
        raise EnvelopeError("invalid json") from exc
    if not isinstance(data, dict):
        raise EnvelopeError("envelope must be a json object")
    missing = [field for field in REQUIRED_FIELDS if field not in data]
    if missing:
        raise EnvelopeError(f"missing fields: {missing}")
    return data


def build_envelope(
    event_type: str,
    aggregate_id: str,
    correlation_id: str,
    payload: dict,
    producer: str = "payment-service",
    event_id: str | None = None,
    occurred_at: datetime | None = None,
) -> dict:
    return {
        "eventId": event_id or str(uuid4()),
        "eventType": event_type,
        "eventVersion": "v1",
        "occurredAt": _iso_z(occurred_at or datetime.now(timezone.utc)),
        "correlationId": correlation_id,
        "aggregateId": aggregate_id,
        "producer": producer,
        "payload": payload,
    }


def routing_key_for(event_type: str) -> str:
    return ROUTING_KEYS.get(event_type, f"{event_type}.v1")


def serialize(envelope: dict) -> bytes:
    return json.dumps(envelope, separators=(",", ":")).encode("utf-8")
