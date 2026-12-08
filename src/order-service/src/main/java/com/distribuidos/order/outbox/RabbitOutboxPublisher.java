package com.distribuidos.order.outbox;

import com.distribuidos.order.model.OutboxEvent;
import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.util.UUID;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import org.springframework.amqp.core.MessageDeliveryMode;
import org.springframework.amqp.rabbit.connection.CorrelationData;
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.stereotype.Component;

/** Publicador RabbitMQ que considera entregado el evento solo después de ACK y sin returns. */
@Component
public class RabbitOutboxPublisher implements OutboxPublisher {

  private static final String PRODUCER = "order-service";

  private final RabbitTemplate rabbitTemplate;
  private final ObjectMapper objectMapper;
  private final OutboxProperties properties;

  public RabbitOutboxPublisher(
      RabbitTemplate rabbitTemplate, ObjectMapper objectMapper, OutboxProperties properties) {
    this.rabbitTemplate = rabbitTemplate;
    this.objectMapper = objectMapper;
    this.properties = properties;
    this.rabbitTemplate.setMandatory(true);
  }

  @Override
  public void publish(OutboxEvent event) {
    String body = serializeEnvelope(event);
    CorrelationData correlationData = new CorrelationData(UUID.randomUUID().toString());

    try {
      rabbitTemplate.convertAndSend(
          properties.getExchange(),
          event.getRoutingKey(),
          body,
          message -> {
            message.getMessageProperties().setDeliveryMode(MessageDeliveryMode.PERSISTENT);
            message.getMessageProperties().setContentType("application/json");
            message.getMessageProperties().setMessageId(event.getEventId());
            message.getMessageProperties().setCorrelationId(event.getCorrelationId());
            return message;
          },
          correlationData);

      CorrelationData.Confirm confirm =
          correlationData
              .getFuture()
              .get(properties.getConfirmTimeout().toMillis(), TimeUnit.MILLISECONDS);
      if (correlationData.getReturned() != null) {
        throw new OutboxPublishException(
            "RabbitMQ returned unroutable event " + event.getEventId());
      }
      if (confirm == null || !confirm.isAck()) {
        throw new OutboxPublishException(
            "RabbitMQ publisher confirm NACK for " + event.getEventId());
      }
    } catch (InterruptedException exception) {
      Thread.currentThread().interrupt();
      throw new OutboxPublishException(
          "Interrupted waiting for confirm of " + event.getEventId(), exception);
    } catch (ExecutionException | TimeoutException | RuntimeException exception) {
      if (exception instanceof OutboxPublishException publishException) {
        throw publishException;
      }
      String message =
          exception instanceof TimeoutException
              ? "RabbitMQ confirm timed out for " + event.getEventId()
              : "RabbitMQ publish failed for " + event.getEventId();
      throw new OutboxPublishException(message, exception);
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
