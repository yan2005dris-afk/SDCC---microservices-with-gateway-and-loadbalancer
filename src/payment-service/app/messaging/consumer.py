"""RabbitMQ consumer for ``orders.payment.queue``."""

from __future__ import annotations

import logging
import threading
import time

import pika

from ..config import Settings
from ..repository import PaymentRepository
from ..service import PaymentService
from .envelope import EnvelopeError, parse_envelope
from .handlers import handle_event
from .publisher import PaymentEventPublisher

logger = logging.getLogger("payment-service.consumer")


class PaymentConsumer:
    """Consumes the payment queue in a background thread and dispatches events."""

    def __init__(
        self, settings: Settings, repository: PaymentRepository, service: PaymentService
    ) -> None:
        self._settings = settings
        self._repository = repository
        self._service = service
        self._connection = None
        self._thread: threading.Thread | None = None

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
        while True:
            try:
                return pika.BlockingConnection(parameters)
            except Exception as exc:  # retry until broker is reachable
                logger.warning("rabbitmq not ready (%s); retrying in 5s", exc)
                time.sleep(5)

    def _run(self) -> None:
        self._connection = self._connect()
        channel = self._connection.channel()
        # La topología (DLX, argumentos) la declara docker/rabbitmq/definitions.json.
        # Redeclararla aquí con otros argumentos rompe con PRECONDITION_FAILED.
        channel.queue_declare(queue=self._settings.payment_queue, passive=True)
        channel.basic_qos(prefetch_count=1)
        publisher = PaymentEventPublisher(channel, self._settings.exchange)
        channel.basic_consume(
            queue=self._settings.payment_queue,
            on_message_callback=lambda ch, method, props, body: self._on_message(
                ch, method, body, publisher
            ),
        )
        logger.info("consumer started queue=%s", self._settings.payment_queue)
        channel.start_consuming()

    def _on_message(self, channel, method, body: bytes, publisher: PaymentEventPublisher) -> None:
        try:
            envelope = parse_envelope(body)
        except EnvelopeError as exc:
            logger.error("invalid envelope (%s); dead-lettering", exc)
            channel.basic_nack(delivery_tag=method.delivery_tag, requeue=False)
            return

        if self._repository.is_processed(envelope["eventId"]):
            logger.info("duplicate eventId=%s; ack", envelope["eventId"])
            channel.basic_ack(delivery_tag=method.delivery_tag)
            return

        try:
            action = handle_event(envelope, self._service, publisher)
            # Marcar solo tras el éxito: si el handler falla, el evento no queda
            # como procesado y puede reintentarse desde la DLQ.
            self._repository.mark_processed(
                envelope["eventId"], envelope["eventType"], envelope["correlationId"]
            )
            logger.info(
                "event=%s order=%s action=%s cid=%s",
                envelope["eventType"],
                envelope["aggregateId"],
                action,
                envelope["correlationId"],
            )
            channel.basic_ack(delivery_tag=method.delivery_tag)
        except Exception:
            logger.exception("failed eventId=%s; dead-lettering", envelope["eventId"])
            channel.basic_nack(delivery_tag=method.delivery_tag, requeue=False)

    def stop(self) -> None:
        try:
            if self._connection and self._connection.is_open:
                self._connection.add_callback_threadsafe(self._connection.close)
        except Exception:  # pragma: no cover - best effort shutdown
            logger.exception("error stopping consumer")
