"""RabbitMQ publisher for payment business events."""

from __future__ import annotations

import logging

import pika

from .envelope import routing_key_for, serialize

logger = logging.getLogger("payment-service.publisher")


class PaymentEventPublisher:
    """Publishes persistent business events to ``sdcc.orders.events``."""

    def __init__(self, channel, exchange: str) -> None:
        self._channel = channel
        self._exchange = exchange

    def publish(self, envelope: dict) -> str:
        routing_key = routing_key_for(envelope["eventType"])
        self._channel.basic_publish(
            exchange=self._exchange,
            routing_key=routing_key,
            body=serialize(envelope),
            mandatory=True,
            properties=pika.BasicProperties(
                content_type="application/json", delivery_mode=2,
                message_id=envelope["eventId"], correlation_id=envelope["correlationId"],
            ),
        )
        logger.info(
            "published eventId=%s routingKey=%s cid=%s",
            envelope["eventId"],
            routing_key,
            envelope["correlationId"],
        )
        return routing_key
