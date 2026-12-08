"""Business-event handlers (framework-free, unit-testable)."""

from __future__ import annotations

from ..domain import AUTHORIZED
from ..service import PaymentService
from .envelope import build_envelope

PAYMENT_REQUESTED = "order.payment.requested"
INVENTORY_RESERVED = "order.inventory.reserved"
COMPENSATION_REQUESTED = "order.compensation.requested"


def build_payment_outcome_event(record) -> dict:
    """Build the business event published after a payment decision (shared with pact tests)."""
    authorized = record.status == AUTHORIZED
    event_type = "order.payment.authorized" if authorized else "order.payment.rejected"
    return build_envelope(
        event_type=event_type,
        aggregate_id=record.order_number,
        correlation_id=record.correlation_id,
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

    if event_type == PAYMENT_REQUESTED:
        record = service.authorize(
            order_number=payload["orderNumber"],
            amount=payload.get("amount", 0),
            correlation_id=correlation_id,
            customer_email=payload.get("customerEmail"),
            currency=payload.get("currency", "USD"),
        )
        _publish_outcome(record, publisher)
        return "authorized" if record.status == AUTHORIZED else "rejected"

    if event_type == COMPENSATION_REQUESTED:
        service.compensate(payload["orderNumber"], correlation_id)
        return "compensated"

    if event_type == INVENTORY_RESERVED:
        # El pago se dispara con order.payment.requested; este evento es informativo.
        return "ignored"

    return "ignored"
