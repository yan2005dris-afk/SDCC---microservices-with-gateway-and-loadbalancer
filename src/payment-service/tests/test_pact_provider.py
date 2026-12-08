"""File-based message-provider check against tests/pacts.

There is no pact broker in CI, so this verifies the single async message
interaction directly: the event payment-service produces must carry the
eventType, version, producer, aggregate and payload fields the consumer expects.
Dynamic fields (eventId, occurredAt) are only checked for presence.
"""

from __future__ import annotations

import json
from decimal import Decimal
from pathlib import Path

from app.domain import AUTHORIZED, PaymentRecord, utcnow
from app.messaging.handlers import build_payment_outcome_event

PACT = (
    Path(__file__).resolve().parents[3]
    / "tests"
    / "pacts"
    / "fulfillment-service-payment-service.json"
)


def _load_interaction() -> dict:
    pact = json.loads(PACT.read_text(encoding="utf-8"))
    assert pact["provider"]["name"] == "payment-service"
    return pact["interactions"][0]["contents"]["content"]


def test_payment_authorized_message_matches_pact():
    expected = _load_interaction()
    record = PaymentRecord(
        payment_id=expected["payload"]["paymentId"],
        order_number=expected["aggregateId"],
        amount=Decimal(str(expected["payload"]["amount"])),
        currency="USD",
        status=AUTHORIZED,
        reason=None,
        correlation_id=expected["correlationId"],
        processed_at=utcnow(),
    )

    produced = build_payment_outcome_event(record)

    for key in ("eventType", "eventVersion", "producer", "aggregateId", "correlationId"):
        assert produced[key] == expected[key], key
    for key, value in expected["payload"].items():
        assert produced["payload"][key] == value, key
    assert produced["eventId"]
    assert produced["occurredAt"]
