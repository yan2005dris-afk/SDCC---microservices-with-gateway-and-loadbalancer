"""Environment-driven configuration for the payment service."""

from __future__ import annotations

import os
from dataclasses import dataclass


def _env(name: str, default: str | None = None) -> str | None:
    value = os.environ.get(name)
    return value if value not in (None, "") else default


@dataclass(frozen=True)
class Settings:
    """Runtime settings resolved from environment variables."""

    db_url: str
    rabbitmq_host: str
    rabbitmq_port: int
    rabbitmq_user: str
    rabbitmq_password: str
    rabbitmq_vhost: str
    payment_queue: str
    exchange: str
    force_outcome: str | None
    consumer_enabled: bool
    port: int
    messaging_max_retries: int = 3
    retry_exchange: str = "sdcc.orders.retry"

    @classmethod
    def from_env(cls) -> "Settings":
        messaging_max_retries = int(_env("MESSAGING_MAX_RETRIES", "3"))
        if messaging_max_retries < 0:
            raise ValueError("MESSAGING_MAX_RETRIES must be >= 0")
        return cls(
            db_url=_env(
                "PAYMENT_DB_URL",
                "postgresql://admin:admin_demo_change_me@localhost:5435/payments_db",
            ),
            rabbitmq_host=_env("RABBITMQ_HOST", "localhost"),
            rabbitmq_port=int(_env("RABBITMQ_PORT", "5672")),
            rabbitmq_user=_env("RABBITMQ_USER", "guest"),
            rabbitmq_password=_env("RABBITMQ_PASSWORD", "guest"),
            rabbitmq_vhost=_env("RABBITMQ_VHOST", "/"),
            payment_queue=_env("PAYMENT_QUEUE", "orders.payment.queue"),
            exchange=_env("PAYMENT_EXCHANGE", "sdcc.orders.events"),
            force_outcome=_env("PAYMENT_FORCE_OUTCOME"),
            consumer_enabled=_env("PAYMENT_CONSUMER_ENABLED", "true").lower()
            in ("1", "true", "yes"),
            port=int(_env("PORT", "8084")),
            messaging_max_retries=messaging_max_retries,
            retry_exchange=_env("MESSAGING_RETRY_EXCHANGE", "sdcc.orders.retry"),
        )
