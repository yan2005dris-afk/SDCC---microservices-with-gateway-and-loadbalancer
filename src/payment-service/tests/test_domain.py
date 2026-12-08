from __future__ import annotations

from datetime import datetime, timezone

from app.domain import decide_outcome, iso_z


def test_request_outcome_wins():
    assert decide_outcome("REJECT", "AUTHORIZE") == "REJECT"


def test_env_outcome_used_when_request_absent():
    assert decide_outcome(None, "REJECT") == "REJECT"


def test_default_is_authorize():
    assert decide_outcome(None, None) == "AUTHORIZE"


def test_invalid_values_ignored():
    assert decide_outcome("whatever", "AUTHORIZE") == "AUTHORIZE"


def test_iso_z():
    moment = datetime(2026, 12, 7, 20, 0, tzinfo=timezone.utc)
    assert iso_z(moment) == "2026-12-07T20:00:00Z"
