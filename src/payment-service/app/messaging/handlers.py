"""Business-event handlers (framework-free, unit-testable)."""

from __future__ import annotations

import uuid

from ..domain import AUTHORIZED
from ..service import PaymentService
from .envelope import build_envelope
from .retry import PermanentEventError

PAYMENT_REQUESTED = "order.payment.requested"
COMPENSATION_REQUESTED = "order.compensation.requested"
_OUTCOME_NS = uuid.UUID("8c1f9fde-536a-4094-afc6-3531ec923881")


def build_payment_outcome_event(record) -> dict:
    """Build the business event published after a payment decision (shared with pact tests)."""
    authorized = record.status == AUTHORIZED
    event_type = "order.payment.authorized" if authorized else "order.payment.rejected"
    return build_envelope(
        event_type=event_type,
        aggregate_id=record.order_number,
        correlation_id=record.correlation_id,
        event_id=str(uuid.uuid5(_OUTCOME_NS, f"{record.payment_id}:{record.status}")),
        payload={
            "orderNumber": record.order_number,
            "paymentId": record.payment_id,
            "status": record.status,
            "amount": float(record.amount),
        },
    )


def _publish_outcome(record, publisher) -> None:
    publisher.publish(build_payment_outcome_event(record))


def handle_event(envelope: dict, service: PaymentService, publisher) -> str:
    """Process one envelope and return a short action label."""
    event_type = envelope["eventType"]
    correlation_id = envelope["correlationId"]
    payload = envelope.get("payload") or {}

    if event_type == "order.inventory.reserved":
        return "ignored"
    if event_type not in (PAYMENT_REQUESTED, COMPENSATION_REQUESTED):
        raise PermanentEventError(f"unsupported event type: {event_type}")
    order_number = payload.get("orderNumber") if isinstance(payload, dict) else None
    if not isinstance(order_number, str) or not order_number.strip() or len(order_number) > 64:
        raise PermanentEventError("invalid payload.orderNumber")

    if event_type == PAYMENT_REQUESTED:
        record = service.authorize(
            order_number=order_number,
            amount=payload.get("amount", 0),
            correlation_id=correlation_id,
            customer_email=payload.get("customerEmail"),
            currency=payload.get("currency", "USD"),
        )
        _publish_outcome(record, publisher)
        return "authorized" if record.status == AUTHORIZED else "rejected"

    service.compensate(order_number, correlation_id)
    return "compensated"
