from __future__ import annotations

from app.domain import AUTHORIZED, VOIDED
from app.messaging.envelope import build_envelope
from app.messaging.handlers import handle_event


class FakePublisher:
    def __init__(self) -> None:
        self.events = []

    def publish(self, envelope):
        self.events.append(envelope)
        return envelope["eventType"]


def _envelope(event_type, payload):
    return build_envelope(event_type, payload.get("orderNumber", "ORD-1"), "cid-1", payload)


def test_payment_requested_authorizes_and_publishes(service):
    publisher = FakePublisher()
    envelope = _envelope(
        "order.payment.requested",
        {"orderNumber": "ORD-1", "amount": 100.0, "currency": "USD"},
    )

    action = handle_event(envelope, service, publisher)

    assert action == "authorized"
    assert publisher.events[0]["eventType"] == "order.payment.authorized"
    assert service.get("ORD-1").status == AUTHORIZED


def test_payment_requested_rejects_when_simulated(repo):
    from app.service import PaymentService

    service = PaymentService(repo, force_outcome="REJECT")
    publisher = FakePublisher()
    envelope = _envelope(
        "order.payment.requested", {"orderNumber": "ORD-2", "amount": 10.0}
    )

    action = handle_event(envelope, service, publisher)

    assert action == "rejected"
    assert publisher.events[0]["eventType"] == "order.payment.rejected"


def test_compensation_voids_authorized_payment(service):
    service.authorize("ORD-3", 50.0, "cid-1")
    publisher = FakePublisher()

    action = handle_event(_envelope("order.compensation.requested", {"orderNumber": "ORD-3"}), service, publisher)

    assert action == "compensated"
    assert service.get("ORD-3").status == VOIDED


def test_inventory_reserved_is_ignored(service):
    publisher = FakePublisher()
    action = handle_event(_envelope("order.inventory.reserved", {"orderNumber": "ORD-4"}), service, publisher)
    assert action == "ignored"
    assert publisher.events == []
