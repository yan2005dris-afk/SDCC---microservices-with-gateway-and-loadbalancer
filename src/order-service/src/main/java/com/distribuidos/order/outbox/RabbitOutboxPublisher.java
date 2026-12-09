package com.distribuidos.order.outbox;

import com.distribuidos.order.messaging.ConfirmedRabbitSender;
import com.distribuidos.order.model.OutboxEvent;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageDeliveryMode;
import org.springframework.amqp.core.MessageProperties;
import org.springframework.stereotype.Component;

/** Publicador RabbitMQ que considera entregado el evento solo después de ACK y sin returns. */
@Component
public class RabbitOutboxPublisher implements OutboxPublisher {

  private static final String PRODUCER = "order-service";

  private final ConfirmedRabbitSender sender;
  private final ObjectMapper objectMapper;
  private final OutboxProperties properties;

  public RabbitOutboxPublisher(
      ConfirmedRabbitSender sender, ObjectMapper objectMapper, OutboxProperties properties) {
    this.sender = sender;
    this.objectMapper = objectMapper;
    this.properties = properties;
  }

  @Override
  public void publish(OutboxEvent event) {
    String body = serializeEnvelope(event);
    MessageProperties messageProperties = new MessageProperties();
    messageProperties.setDeliveryMode(MessageDeliveryMode.PERSISTENT);
    messageProperties.setContentType(MessageProperties.CONTENT_TYPE_JSON);
    messageProperties.setMessageId(event.getEventId());
    messageProperties.setCorrelationId(event.getCorrelationId());

    try {
      sender.send(
          properties.getExchange(),
          event.getRoutingKey(),
          new Message(body.getBytes(StandardCharsets.UTF_8), messageProperties),
          properties.getConfirmTimeout());
    } catch (IllegalStateException exception) {
      throw new OutboxPublishException(exception.getMessage(), exception);
    }
  }

  private String serializeEnvelope(OutboxEvent event) {
    try {
      JsonNode payload = objectMapper.readTree(event.getPayload());
      if (payload == null) {
        throw new OutboxPublishException("Outbox payload is empty for " + event.getEventId());
      }
      return objectMapper.writeValueAsString(
          new OutboxEnvelope(
              event.getEventId(),
              event.getEventType(),
              event.getEventVersion(),
              event.getCreatedAt().toString(),
              event.getCorrelationId(),
              event.getAggregateId(),
              PRODUCER,
              payload));
    } catch (JsonProcessingException exception) {
      throw new OutboxPublishException("Invalid JSON payload for " + event.getEventId(), exception);
    }
  }

  private record OutboxEnvelope(
      String eventId,
      String eventType,
      String eventVersion,
      String occurredAt,
      String correlationId,
      String aggregateId,
      String producer,
      JsonNode payload) {}
}
