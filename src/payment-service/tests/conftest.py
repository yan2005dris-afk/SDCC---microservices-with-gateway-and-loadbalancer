from __future__ import annotations

from dataclasses import replace

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.domain import PaymentRecord
from app.main import create_app
from app.repository import DuplicateOrderError
from app.service import PaymentService


class InMemoryPaymentRepository:
    def __init__(self) -> None:
        self.payments: dict[str, PaymentRecord] = {}
        self.inbox: set[str] = set()

    def get_by_order_number(self, order_number: str) -> PaymentRecord | None:
        return self.payments.get(order_number)

    def insert(self, record: PaymentRecord) -> PaymentRecord:
        if record.order_number in self.payments:
            raise DuplicateOrderError(record.order_number)
        self.payments[record.order_number] = record
        return record

    def update_status(self, order_number, status, reason):
        record = self.payments.get(order_number)
        if record is None:
            return None
        updated = replace(record, status=status, reason=reason)
        self.payments[order_number] = updated
        return updated

    def inbox_seen(self, event_id, event_type, correlation_id):
        if event_id in self.inbox:
            return True
        self.inbox.add(event_id)
        return False


@pytest.fixture
def repo() -> InMemoryPaymentRepository:
    return InMemoryPaymentRepository()


@pytest.fixture
def service(repo) -> PaymentService:
    return PaymentService(repo, force_outcome=None)


@pytest.fixture
def client(service) -> TestClient:
    app = create_app(settings=Settings.from_env(), service=service)
    return TestClient(app)
