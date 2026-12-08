"""Payment domain types and pure decision rules."""

from __future__ import annotations

import uuid
from dataclasses import dataclass
from datetime import datetime, timezone
from decimal import Decimal

AUTHORIZED = "AUTHORIZED"
REJECTED = "REJECTED"
VOIDED = "VOIDED"
REFUNDED = "REFUNDED"

VALID_OUTCOMES = frozenset({"AUTHORIZE", "REJECT"})


@dataclass(frozen=True)
class PaymentRecord:
    """Persisted payment aggregate."""

    payment_id: str
    order_number: str
    amount: Decimal
    currency: str
    status: str
    reason: str | None
    correlation_id: str
    processed_at: datetime


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def new_payment_id() -> str:
    return "pay-" + uuid.uuid4().hex[:8]


def decide_outcome(simulate: str | None, forced: str | None) -> str:
    """Resolve the simulated outcome: request value > env value > AUTHORIZE."""
    for value in (simulate, forced):
        if value:
            normalized = value.strip().upper()
            if normalized in VALID_OUTCOMES:
                return normalized
    return "AUTHORIZE"


def iso_z(moment: datetime) -> str:
    """Render an aware datetime as ISO-8601 with a trailing Z."""
    if moment.tzinfo is None:
        moment = moment.replace(tzinfo=timezone.utc)
    return moment.astimezone(timezone.utc).isoformat().replace("+00:00", "Z")
