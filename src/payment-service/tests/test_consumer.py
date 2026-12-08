from __future__ import annotations

from decimal import Decimal
from types import SimpleNamespace

from app.config import Settings
from app.domain import AUTHORIZED, PaymentRecord, utcnow
from app.messaging.consumer import PaymentConsumer
from app.messaging.envelope import build_envelope, serialize


class FakeRepo:
    def __init__(self) -> None:
        self.processed: set[str] = set()

    def is_processed(self, event_id):
        return event_id in self.processed

    def mark_processed(self, event_id, event_type, correlation_id):
        self.processed.add(event_id)


class FakeChannel:
    def __init__(self) -> None:
        self.acked: list[int] = []
        self.nacked: list[tuple[int, bool]] = []

    def basic_ack(self, delivery_tag):
        self.acked.append(delivery_tag)

    def basic_nack(self, delivery_tag, requeue):
        self.nacked.append((delivery_tag, requeue))


class FakePublisher:
    def __init__(self) -> None:
        self.events: list[dict] = []

    def publish(self, envelope):
        self.events.append(envelope)
        return envelope["eventType"]


class OkService:
    def authorize(self, **kwargs):
        return PaymentRecord(
            "pay-1", kwargs["order_number"], Decimal("10"), "USD",
            AUTHORIZED, None, kwargs["correlation_id"], utcnow(),
        )

    def compensate(self, *args):
        return None


class BoomService:
    def authorize(self, **kwargs):
        raise RuntimeError("boom")


def _message(event_type="order.payment.requested"):
    envelope = build_envelope(
        event_type, "ORD-1", "cid-1", {"orderNumber": "ORD-1", "amount": 10.0}
    )
    return serialize(envelope), envelope


def _consumer(service, repo):
    return PaymentConsumer(Settings.from_env(), repo, service)


def test_success_acks_and_marks_processed():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()
    body, envelope = _message()

    _consumer(OkService(), repo)._on_message(channel, SimpleNamespace(delivery_tag=1), body, publisher)

    assert channel.acked == [1]
    assert repo.is_processed(envelope["eventId"])
    assert publisher.events[0]["eventType"] == "order.payment.authorized"


def test_duplicate_acks_without_processing():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()
    body, envelope = _message()
    repo.processed.add(envelope["eventId"])

    _consumer(OkService(), repo)._on_message(channel, SimpleNamespace(delivery_tag=2), body, publisher)

    assert channel.acked == [2]
    assert publisher.events == []


def test_failure_dead_letters_and_does_not_mark_processed():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()
    body, envelope = _message()

    _consumer(BoomService(), repo)._on_message(
        channel, SimpleNamespace(delivery_tag=3), body, publisher
    )

    assert channel.nacked == [(3, False)]
    assert not repo.is_processed(envelope["eventId"])


def test_invalid_envelope_dead_letters():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()

    _consumer(OkService(), repo)._on_message(
        channel, SimpleNamespace(delivery_tag=4), b"not-json", publisher
    )

    assert channel.nacked == [(4, False)]
