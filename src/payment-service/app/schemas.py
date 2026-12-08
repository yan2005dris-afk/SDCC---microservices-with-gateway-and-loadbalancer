"""HTTP request/response schemas (camelCase contract)."""

from __future__ import annotations

from pydantic import BaseModel, ConfigDict, Field


class PaymentRequest(BaseModel):
    model_config = ConfigDict(extra="ignore")

    orderNumber: str = Field(min_length=1)
    customerEmail: str | None = None
    amount: float = Field(ge=0)
    currency: str = "USD"
    simulateOutcome: str | None = None


class PaymentResponse(BaseModel):
    paymentId: str
    orderNumber: str
    amount: float
    status: str
    reason: str | None = None
    correlationId: str
    processedAt: str
