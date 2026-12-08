"""Payment application service."""

from __future__ import annotations

from decimal import Decimal

from .domain import (
    AUTHORIZED,
    REJECTED,
    VOIDED,
    PaymentRecord,
    decide_outcome,
    new_payment_id,
    utcnow,
)
from .repository import DuplicateOrderError, PaymentRepository


class PaymentService:
    """Authorizes, rejects and compensates simulated payments idempotently."""

    def __init__(self, repository: PaymentRepository, force_outcome: str | None = None) -> None:
        self._repository = repository
        self._force_outcome = force_outcome

    def authorize(
        self,
        order_number: str,
        amount: float | Decimal,
        correlation_id: str,
        customer_email: str | None = None,
        currency: str = "USD",
        simulate_outcome: str | None = None,
    ) -> PaymentRecord:
        existing = self._repository.get_by_order_number(order_number)
        if existing is not None:
            return existing

        outcome = decide_outcome(simulate_outcome, self._force_outcome)
        status = AUTHORIZED if outcome == "AUTHORIZE" else REJECTED
        record = PaymentRecord(
            payment_id=new_payment_id(),
            order_number=order_number,
            amount=Decimal(str(amount)),
            currency=(currency or "USD").upper(),
            status=status,
            reason=None if status == AUTHORIZED else "SIMULATED_REJECT",
            correlation_id=correlation_id,
            processed_at=utcnow(),
        )
        try:
            return self._repository.insert(record)
        except DuplicateOrderError:
            return self._repository.get_by_order_number(order_number) or record

    def get(self, order_number: str) -> PaymentRecord | None:
        return self._repository.get_by_order_number(order_number)

    def compensate(self, order_number: str, correlation_id: str) -> PaymentRecord | None:
        existing = self._repository.get_by_order_number(order_number)
        if existing is None:
            return None
        if existing.status == AUTHORIZED:
            return self._repository.update_status(order_number, VOIDED, "COMPENSATED")
        return existing
