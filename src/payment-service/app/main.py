"""FastAPI application factory for the payment service."""

from __future__ import annotations

import logging

from fastapi import FastAPI

from .api import build_router
from .config import Settings
from .service import PaymentService

logger = logging.getLogger("payment-service")


def create_app(settings: Settings | None = None, service: PaymentService | None = None) -> FastAPI:
    """Build the ASGI app. Pass ``service`` in tests to avoid touching PostgreSQL."""
    settings = settings or Settings.from_env()
    # Sin esto el root logger queda en WARNING y se pierden los logs INFO con cid.
    logging.basicConfig(
        level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s"
    )
    app = FastAPI(title="payment-service", version="1.0.0")
    app.state.settings = settings
    provided_service = service is not None

    if service is None:
        import psycopg

        from .db import connect, ensure_schema
        from .repository import PostgresPaymentRepository

        connection = connect(settings)
        ensure_schema(connection)
        repository = PostgresPaymentRepository(
            connection, reconnect=lambda: psycopg.connect(settings.db_url)
        )
        service = PaymentService(repository, settings.force_outcome)
        app.state.repository = repository

    app.state.service = service
    app.include_router(build_router(service))

    @app.get("/health")
    def health() -> dict:
        return {"status": "ok", "service": "payment-service"}

    if not provided_service and settings.consumer_enabled:
        from .messaging.consumer import PaymentConsumer

        consumer = PaymentConsumer(settings, app.state.repository, service)
        app.state.consumer = consumer

        @app.on_event("startup")
        def _start_consumer() -> None:  # pragma: no cover - requires broker
            consumer.start()

        @app.on_event("shutdown")
        def _stop_consumer() -> None:  # pragma: no cover - requires broker
            consumer.stop()

    return app
