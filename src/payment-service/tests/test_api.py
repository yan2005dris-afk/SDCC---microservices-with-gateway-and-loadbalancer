from __future__ import annotations

BODY = {
    "orderNumber": "ORD-abc123",
    "customerEmail": "juan@example.invalid",
    "amount": 3799.98,
    "currency": "USD",
}


def test_authorize_returns_200_authorized(client):
    response = client.post(
        "/api/payments", json={**BODY, "simulateOutcome": "AUTHORIZE"},
        headers={"X-Correlation-Id": "cid-1"},
    )
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "AUTHORIZED"
    assert data["orderNumber"] == "ORD-abc123"
    assert data["correlationId"] == "cid-1"
    assert data["paymentId"].startswith("pay-")


def test_reject_returns_402_rejected(client):
    response = client.post("/api/payments", json={**BODY, "simulateOutcome": "REJECT"})
    assert response.status_code == 402
    data = response.json()
    assert data["status"] == "REJECTED"
    assert data["reason"] == "SIMULATED_REJECT"


def test_idempotent_repeat_returns_same_payment(client):
    first = client.post("/api/payments", json=BODY).json()
    second = client.post("/api/payments", json=BODY).json()
    assert first["paymentId"] == second["paymentId"]
    assert first["status"] == second["status"]


def test_get_existing_and_missing(client):
    created = client.post("/api/payments", json=BODY).json()
    found = client.get(f"/api/payments/{created['orderNumber']}")
    assert found.status_code == 200
    assert found.json()["paymentId"] == created["paymentId"]

    missing = client.get("/api/payments/ORD-nope")
    assert missing.status_code == 404


def test_health(client):
    assert client.get("/health").json()["status"] == "ok"
