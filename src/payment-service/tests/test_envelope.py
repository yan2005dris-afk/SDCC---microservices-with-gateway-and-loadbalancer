from __future__ import annotations

import json

import pytest

from app.messaging.envelope import (
    EnvelopeError,
    build_envelope,
    parse_envelope,
    routing_key_for,
    serialize,
)


def test_build_and_parse_roundtrip():
    envelope = build_envelope(
        "order.payment.authorized", "ORD-1", "cid-1", {"orderNumber": "ORD-1"}
    )
    parsed = parse_envelope(serialize(envelope))
    assert parsed["eventId"] == envelope["eventId"]
    assert parsed["producer"] == "payment-service"
    assert parsed["eventVersion"] == "v1"


def test_parse_rejects_missing_fields():
    with pytest.raises(EnvelopeError):
        parse_envelope(json.dumps({"eventId": "x"}))


def test_parse_rejects_invalid_json():
    with pytest.raises(EnvelopeError):
        parse_envelope(b"not-json")


def test_routing_keys():
    assert routing_key_for("order.payment.authorized") == "order.payment.authorized.v1"
    assert routing_key_for("order.payment.rejected") == "order.payment.rejected.v1"
