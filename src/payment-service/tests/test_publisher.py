from __future__ import annotations

import logging

from app.messaging.envelope import build_envelope
from app.messaging.publisher import PaymentEventPublisher


class FakeChannel:
    def __init__(self) -> None:
        self.calls: list[dict] = []

    def basic_publish(self, **kwargs):
        self.calls.append(kwargs)


def test_publish_logs_event_id_and_correlation_id(caplog):
    channel = FakeChannel()
    publisher = PaymentEventPublisher(channel, "sdcc.orders.events")
    envelope = build_envelope(
        "order.payment.authorized", "ORD-1", "cid-1", {"orderNumber": "ORD-1"}
    )

    with caplog.at_level(logging.INFO, logger="payment-service.publisher"):
        routing_key = publisher.publish(envelope)

    assert routing_key == "order.payment.authorized.v1"
    assert channel.calls[0]["routing_key"] == routing_key
    assert f"eventId={envelope['eventId']}" in caplog.text
    assert "cid=cid-1" in caplog.text
