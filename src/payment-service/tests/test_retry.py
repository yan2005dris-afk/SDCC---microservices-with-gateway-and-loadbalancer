from unittest.mock import Mock

import pika
import pytest
from psycopg import OperationalError

from app.config import Settings
from app.messaging.retry import PermanentEventError, RetryPolicy, republish_for_retry, retry_count


def test_retry_count_defaults_zero_and_parses_header():
    for value, count in [(None, 0), ("invalid", 0), (-1, 0), (True, 0), (2, 2), ("3", 3)]:
        assert retry_count(pika.BasicProperties(headers={"x-retry-count": value})) == count
    assert retry_count(None) == 0


def test_policy_retries_transient_below_max():
    assert RetryPolicy(3, "retry").decide(OperationalError("db"), 2) == "retry"


def test_policy_dead_letters_when_exhausted():
    assert RetryPolicy(3, "retry").decide(RuntimeError("offline"), 3) == "dead_letter"


def test_policy_dead_letters_permanent_immediately():
    assert RetryPolicy(3, "retry").decide(PermanentEventError("invalid"), 0) == "dead_letter"


def test_republish_copies_body_ids_and_increments_header():
    channel = Mock()
    properties = pika.BasicProperties(
        headers={"x-retry-count": 1, "custom": "preserved"}, message_id="event",
        correlation_id="cid", content_type="application/json", timestamp=20,
    )
    body = b"unchanged"
    republish_for_retry(channel, "retry", "source", body, properties, 2, RuntimeError("x" * 300))
    channel.basic_publish.assert_called_once()
    call = channel.basic_publish.call_args.kwargs
    assert (call["exchange"], call["routing_key"], call["body"], call["mandatory"]) == ("retry", "source", body, True)
    copied = call["properties"]
    assert (copied.message_id, copied.correlation_id, copied.content_type, copied.timestamp, copied.delivery_mode) == (
        "event", "cid", "application/json", 20, 2,
    )
    assert copied.headers == {"x-retry-count": 2, "x-last-error": "x" * 256, "custom": "preserved"}
    assert properties.headers["x-retry-count"] == 1


def test_negative_max_retries_rejected_at_startup(monkeypatch):
    monkeypatch.setenv("MESSAGING_MAX_RETRIES", "-1")
    with pytest.raises(ValueError, match="MESSAGING_MAX_RETRIES"):
        Settings.from_env()
