"""RabbitMQ consumer for ``orders.payment.queue``."""

from __future__ import annotations

import logging
import threading
from datetime import datetime

import pika

from ..config import Settings
from ..repository import PaymentRepository
from ..service import PaymentService
from .envelope import EnvelopeError, parse_envelope
from .handlers import handle_event
from .publisher import PaymentEventPublisher
from .retry import PermanentEventError, RetryPolicy, is_transient, republish_for_retry, retry_count

logger = logging.getLogger("payment-service.consumer")


class PaymentConsumer:
    """Consumes the payment queue in a background thread and dispatches events."""

    def __init__(
        self, settings: Settings, repository: PaymentRepository, service: PaymentService
    ) -> None:
        self._settings = settings
        self._repository = repository
        self._service = service
        self._retry_policy = RetryPolicy(settings.messaging_max_retries, settings.retry_exchange)
        self._connection = None
        self._thread: threading.Thread | None = None
        self._stopping = threading.Event()

    def start(self) -> None:
        self._thread = threading.Thread(target=self._run, name="payment-consumer", daemon=True)
        self._thread.start()

    def _connect(self):
        parameters = pika.ConnectionParameters(
            host=self._settings.rabbitmq_host,
            port=self._settings.rabbitmq_port,
            virtual_host=self._settings.rabbitmq_vhost,
            credentials=pika.PlainCredentials(
                self._settings.rabbitmq_user, self._settings.rabbitmq_password
            ),
            heartbeat=30,
        )
        while not self._stopping.is_set():
            try:
                return pika.BlockingConnection(parameters)
            except Exception as exc:  # retry until broker is reachable
                logger.warning("rabbitmq not ready (%s); retrying in 5s", exc)
                self._stopping.wait(5)
        return None

    def _run(self) -> None:
        # Reconnect loop: a broker/channel failure must not kill the consumer
        # thread silently. Each round rebuilds connection, channel and publisher.
        while not self._stopping.is_set():
            try:
                self._connection = self._connect()
                if self._connection is None:
                    break
                channel = self._connection.channel()
                # La topología (DLX, argumentos) la declara docker/rabbitmq/definitions.json.
                # Redeclararla aquí con otros argumentos rompe con PRECONDITION_FAILED.
                channel.queue_declare(queue=self._settings.payment_queue, passive=True)
                channel.basic_qos(prefetch_count=1)
                channel.confirm_delivery()
                publisher = PaymentEventPublisher(channel, self._settings.exchange)
                channel.basic_consume(
                    queue=self._settings.payment_queue,
                    on_message_callback=lambda ch, method, props, body: self._on_message(
                        ch, method, props, body, publisher
                    ),
                )
                logger.info("consumer started queue=%s", self._settings.payment_queue)
                channel.start_consuming()
            except Exception:
                if self._stopping.is_set():
                    break
                logger.exception("consumer connection lost; reconnecting in 5s")
            if not self._stopping.is_set():
                self._stopping.wait(5)

    def _on_message(self, channel, method, properties, body: bytes, publisher: PaymentEventPublisher) -> None:
        try:
            envelope = parse_envelope(body)
        except (EnvelopeError, UnicodeDecodeError):
            self._dead_letter(channel, method, None, "invalid_envelope")
            return

        event_id = envelope["eventId"]
        try:
            for field, max_length in (("eventId", 64), ("eventType", 100), ("correlationId", 128), ("aggregateId", 64)):
                value = envelope[field]
                if not isinstance(value, str) or not value.strip() or len(value) > max_length:
                    raise PermanentEventError(f"invalid {field}")
            if envelope["producer"] != "order-service":
                raise PermanentEventError("unsupported producer")
            if not isinstance(envelope["occurredAt"], str):
                raise PermanentEventError("invalid occurredAt")
            occurred_at = datetime.fromisoformat(envelope["occurredAt"].replace("Z", "+00:00"))
            if occurred_at.tzinfo is None:
                raise PermanentEventError("invalid occurredAt")

            if self._repository.is_processed(event_id):
                logger.info("event.deduplicated eventId=%s", event_id)
            else:
                action = handle_event(envelope, self._service, publisher)
                self._repository.mark_processed(
                    event_id, envelope["eventType"], envelope["correlationId"],
                    occurred_at, envelope["aggregateId"],
                )
                logger.info(
                    "event.processed eventId=%s eventType=%s order=%s action=%s cid=%s",
                    event_id, envelope["eventType"], envelope["aggregateId"], action,
                    envelope["correlationId"],
                )
        except Exception as exc:
            self._on_failure(channel, method, properties, body, envelope, exc)
            return
        channel.basic_ack(delivery_tag=method.delivery_tag)

    def _on_failure(self, channel, method, properties, body, envelope, exc) -> None:
        event_id = envelope["eventId"]
        count = retry_count(properties)
        if self._retry_policy.decide(exc, count) == "retry":
            try:
                republish_for_retry(
                    channel, self._retry_policy.exchange, self._settings.payment_queue,
                    body, properties, count + 1, exc,
                )
            except Exception:
                logger.exception("retry publication failed eventId=%s", event_id)
                self._dead_letter(channel, method, event_id, "retry_publish_failed")
                return
            logger.warning(
                "event.retry.scheduled eventId=%s attempt=%s/%s cid=%s error=%s",
                event_id, count + 1, self._retry_policy.max_retries, envelope["correlationId"], exc,
            )
            channel.basic_ack(delivery_tag=method.delivery_tag)
        else:
            reason = "retries_exhausted" if is_transient(exc) else "permanent"
            self._dead_letter(channel, method, event_id, reason)

    def _dead_letter(self, channel, method, event_id, reason) -> None:
        channel.basic_nack(delivery_tag=method.delivery_tag, requeue=False)
        logger.warning("event.dead_lettered eventId=%s reason=%s", event_id, reason)

    def stop(self) -> None:
        self._stopping.set()
        try:
            if self._connection and self._connection.is_open:
                self._connection.add_callback_threadsafe(self._connection.close)
        except Exception:  # pragma: no cover - best effort shutdown
            logger.exception("error stopping consumer")
