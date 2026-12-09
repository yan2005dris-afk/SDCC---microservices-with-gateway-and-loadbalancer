from __future__ import annotations

from decimal import Decimal
from datetime import datetime
from types import SimpleNamespace

import pika

from app.config import Settings
from app.domain import AUTHORIZED, PaymentRecord, utcnow
from app.messaging.consumer import PaymentConsumer
from app.messaging.envelope import build_envelope, serialize
from app.messaging.retry import PermanentEventError
from app.repository import PostgresPaymentRepository


class FakeRepo:
    def __init__(self, calls=None) -> None:
        self.processed: set[str] = set()
        self.calls = calls if calls is not None else []

    def is_processed(self, event_id):
        return event_id in self.processed

    def mark_processed(self, event_id, event_type, correlation_id, occurred_at=None, aggregate_id=None):
        self.calls.append("mark")
        self.processed.add(event_id)


class FakeChannel:
    def __init__(self, calls=None, publish_failure=False) -> None:
        self.acked: list[int] = []
        self.nacked: list[tuple[int, bool]] = []
        self.published = []
        self.calls = calls if calls is not None else []
        self.publish_failure = publish_failure

    def basic_ack(self, delivery_tag):
        self.calls.append("ack")
        self.acked.append(delivery_tag)

    def basic_nack(self, delivery_tag, requeue):
        self.nacked.append((delivery_tag, requeue))

    def basic_publish(self, **kwargs):
        self.calls.append("retry")
        self.published.append(kwargs)
        if self.publish_failure:
            raise pika.exceptions.NackError([])


class FakePublisher:
    def __init__(self, calls=None) -> None:
        self.events: list[dict] = []
        self.calls = calls if calls is not None else []

    def publish(self, envelope):
        self.calls.append("publish")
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
        event_type, "ORD-1", "cid-1", {"orderNumber": "ORD-1", "amount": 10.0},
        producer="order-service",
    )
    return serialize(envelope), envelope


def _consumer(service, repo):
    return PaymentConsumer(Settings.from_env(), repo, service)


def test_success_acks_after_mark_processed():
    calls = []
    repo, channel, publisher = FakeRepo(calls), FakeChannel(calls), FakePublisher(calls)
    body, envelope = _message()

    _consumer(OkService(), repo)._on_message(channel, SimpleNamespace(delivery_tag=1), None, body, publisher)

    assert channel.acked == [1]
    assert repo.is_processed(envelope["eventId"])
    assert publisher.events[0]["eventType"] == "order.payment.authorized"
    assert calls == ["publish", "mark", "ack"]


def test_duplicate_acks_without_processing():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()
    body, envelope = _message()
    repo.processed.add(envelope["eventId"])

    _consumer(OkService(), repo)._on_message(channel, SimpleNamespace(delivery_tag=2), None, body, publisher)

    assert channel.acked == [2]
    assert publisher.events == []


def test_transient_failure_exhausted_dead_letters():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()
    body, envelope = _message()

    _consumer(BoomService(), repo)._on_message(
        channel, SimpleNamespace(delivery_tag=3), pika.BasicProperties(headers={"x-retry-count": 3}), body, publisher
    )

    assert channel.nacked == [(3, False)]
    assert not repo.is_processed(envelope["eventId"])
    assert channel.published == []


def test_invalid_envelope_dead_letters():
    repo, channel, publisher = FakeRepo(), FakeChannel(), FakePublisher()

    _consumer(OkService(), repo)._on_message(
        channel, SimpleNamespace(delivery_tag=4), None, b"not-json", publisher
    )

    assert channel.nacked == [(4, False)]


def test_transient_failure_republishes_to_retry_exchange_and_acks():
    class UnavailableInbox(FakeRepo):
        def is_processed(self, event_id):
            raise RuntimeError("database unavailable")

    body, _ = _message()
    channel = FakeChannel()
    _consumer(OkService(), UnavailableInbox())._on_message(
        channel, SimpleNamespace(delivery_tag=5), None, body, FakePublisher()
    )
    assert channel.calls == ["retry", "ack"]
    assert channel.nacked == []
    sent, = channel.published
    assert sent["exchange"] == "sdcc.orders.retry"
    assert sent["routing_key"] == "orders.payment.queue"
    assert sent["properties"].headers["x-retry-count"] == 1


def test_permanent_failure_dead_letters_without_retry():
    class InvalidService:
        def authorize(self, **kwargs):
            raise PermanentEventError("invalid input")

    channel = FakeChannel()
    _consumer(InvalidService(), FakeRepo())._on_message(
        channel, SimpleNamespace(delivery_tag=6), None, _message()[0], FakePublisher()
    )
    assert channel.nacked == [(6, False)]
    assert channel.acked == channel.published == []


def test_retry_publish_failure_dead_letters():
    channel = FakeChannel(publish_failure=True)
    _consumer(BoomService(), FakeRepo())._on_message(
        channel, SimpleNamespace(delivery_tag=7), None, _message()[0], FakePublisher()
    )
    assert len(channel.published) == 1
    assert channel.nacked == [(7, False)]
    assert channel.acked == []


def test_mark_processed_persists_occurred_at_and_aggregate_id():
    from unittest.mock import MagicMock

    body, envelope = _message()
    connection = MagicMock()
    cursor = connection.cursor.return_value.__enter__.return_value
    cursor.fetchone.return_value = None
    channel = FakeChannel()
    _consumer(OkService(), PostgresPaymentRepository(connection))._on_message(
        channel, SimpleNamespace(delivery_tag=8), None, body, FakePublisher()
    )
    sql, parameters = cursor.execute.call_args.args
    assert "occurred_at, aggregate_id" in sql
    assert parameters == (
        envelope["eventId"], envelope["eventType"], envelope["correlationId"],
        datetime.fromisoformat(envelope["occurredAt"].replace("Z", "+00:00")), envelope["aggregateId"],
    )
    connection.commit.assert_called_once_with()
    assert channel.acked == [8]


def test_transient_inbox_retry_can_reconnect_to_postgres():
    from unittest.mock import MagicMock

    connection = MagicMock(closed=True)
    healthy = MagicMock(closed=False)
    healthy.cursor.return_value.__enter__.return_value.fetchone.return_value = None
    reconnect = MagicMock(return_value=healthy)
    channel = FakeChannel()
    _consumer(OkService(), PostgresPaymentRepository(connection, reconnect))._on_message(
        channel, SimpleNamespace(delivery_tag=9), None, _message()[0], FakePublisher()
    )
    reconnect.assert_called_once_with()
    healthy.commit.assert_called_once_with()
    assert channel.acked == [9]


class _FakeStopEvent:
    """Event-like double whose wait never sleeps (keeps the test instant)."""

    def __init__(self):
        self._set = False

    def is_set(self):
        return self._set

    def set(self):
        self._set = True

    def wait(self, timeout=None):
        return self._set


def test_run_reconnects_after_channel_error():
    from unittest.mock import Mock

    consumer = _consumer(OkService(), FakeRepo())
    stop_event = _FakeStopEvent()
    consumer._stopping = stop_event

    channel = Mock()

    attempts = {"count": 0}

    def start_consuming():
        attempts["count"] += 1
        if attempts["count"] == 1:
            raise RuntimeError("channel closed")
        stop_event.set()
        raise RuntimeError("broker closed")

    channel.start_consuming.side_effect = start_consuming
    connection = Mock()
    connection.channel.return_value = channel
    consumer._connect = Mock(return_value=connection)

    consumer._run()

    assert consumer._connect.call_count == 2
    assert channel.confirm_delivery.call_count == 2
