"""HTTP routes for the payment service."""

from __future__ import annotations

import logging
import uuid

from fastapi import APIRouter, Request
from fastapi.responses import JSONResponse

from .domain import AUTHORIZED, PaymentRecord, iso_z
from .schemas import PaymentRequest
from .service import PaymentService

logger = logging.getLogger("payment-service.api")


def _correlation_id(request: Request) -> str:
    return (
        request.headers.get("X-Correlation-Id")
        or request.headers.get("x-correlation-id")
        or str(uuid.uuid4())
    )


def _payload(record: PaymentRecord) -> dict:
    return {
        "paymentId": record.payment_id,
        "orderNumber": record.order_number,
        "amount": float(record.amount),
        "status": record.status,
        "reason": record.reason,
        "correlationId": record.correlation_id,
        "processedAt": iso_z(record.processed_at),
    }


def build_router(service: PaymentService) -> APIRouter:
    router = APIRouter(prefix="/api/payments", tags=["payments"])

    @router.post("")
    def authorize(payment: PaymentRequest, request: Request) -> JSONResponse:
        record = service.authorize(
            order_number=payment.orderNumber,
            amount=payment.amount,
            correlation_id=_correlation_id(request),
            customer_email=payment.customerEmail,
            currency=payment.currency,
            simulate_outcome=payment.simulateOutcome,
        )
        logger.info(
            "event=payment.authorized orderNumber=%s status=%s cid=%s",
            record.order_number,
            record.status,
            record.correlation_id,
        )
        status_code = 200 if record.status == AUTHORIZED else 402
        return JSONResponse(status_code=status_code, content=_payload(record))

    @router.get("/{order_number}")
    def get_payment(order_number: str) -> JSONResponse:
        record = service.get(order_number)
        if record is None:
            return JSONResponse(
                status_code=404,
                content={"detail": "payment not found", "orderNumber": order_number},
            )
        return JSONResponse(status_code=200, content=_payload(record))

    return router
