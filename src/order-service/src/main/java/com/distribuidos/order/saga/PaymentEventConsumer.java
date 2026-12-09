package com.distribuidos.order.saga;

import com.distribuidos.order.messaging.ConsumerFailureHandler;
import com.distribuidos.order.messaging.PermanentMessageException;
import com.distribuidos.order.observability.MdcKeys;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rabbitmq.client.Channel;
import java.nio.charset.StandardCharsets;
import java.time.OffsetDateTime;
import java.time.format.DateTimeParseException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/**
 * Consumidor idempotente de eventos de pago desde {@code payment-service} (Python).
 *
 * <p>Procesa {@code order.payment.authorized.v1} y {@code order.payment.rejected.v1} desde la cola
 * {@code orders.saga.events.queue}. Deduplica por {@code eventId} usando {@code
 * IdempotentInboxService}.
 *
 * <p><b>Restricción de autoridad:</b> la transición de la Saga es responsabilidad del orquestador
 * síncrono REST. Este consumidor solo registra eventos para observabilidad.
 */
@Component
@ConditionalOnProperty(
    name = "sdcc.payment.events.enabled",
    havingValue = "true",
    matchIfMissing = true)
public class PaymentEventConsumer {

  public static final String QUEUE = "orders.saga.events.queue";

  private static final Logger log = LoggerFactory.getLogger(PaymentEventConsumer.class);

  private final ObjectMapper objectMapper;
  private final IdempotentInboxService inbox;
  private final OrderSagaRepository sagaRepository;
  private final ConsumerFailureHandler failureHandler;

  public PaymentEventConsumer(
      ObjectMapper objectMapper,
      IdempotentInboxService inbox,
      OrderSagaRepository sagaRepository,
      ConsumerFailureHandler failureHandler) {
    this.objectMapper = objectMapper;
    this.inbox = inbox;
    this.sagaRepository = sagaRepository;
    this.failureHandler = failureHandler;
  }

  @RabbitListener(queues = QUEUE, ackMode = "MANUAL")
  public void onMessage(Message message, Channel channel) throws Exception {
    String eventId = null;
    String correlationId = null;
    try {
      String body = new String(message.getBody(), StandardCharsets.UTF_8);
      JsonNode envelope = objectMapper.readTree(body);
      if (envelope == null || !envelope.isObject()) {
        throw new PermanentMessageException("expected object envelope");
      }

      eventId = envelope.path("eventId").textValue();
      String eventType = envelope.path("eventType").textValue();
      correlationId = envelope.path("correlationId").textValue();
      validateRequired(eventId, "eventId", 64);
      validateRequired(eventType, "eventType", 100);
      validateRequired(correlationId, "correlationId", 128);

      MDC.put(MdcKeys.CORRELATION_ID, correlationId);

      if (!isPaymentEvent(eventType)) {
        log.debug("event.ignored eventId={} eventType={} (no payment event)", eventId, eventType);
      } else if (!"payment-service".equals(envelope.path("producer").asText())) {
        // order-service también publica estos eventos desde su Outbox: no son del pago.
        log.info(
            "event.ignored eventId={} producer={} (not payment-service)",
            eventId,
            envelope.path("producer").asText());
      } else {
        String orderNumber = envelope.path("aggregateId").textValue();
        if (orderNumber != null && orderNumber.length() > 64) {
          throw new PermanentMessageException("invalid aggregateId");
        }
        String status = envelope.path("payload").path("status").asText();
        var meta =
            new InboxEventMetadata(
                eventId,
                eventType,
                "PaymentEventConsumer",
                correlationId,
                parseOccurredAt(envelope.path("occurredAt").asText()),
                orderNumber);
        boolean first =
            inbox.processIdempotently(
                meta, () -> logSagaState(orderNumber, status, meta.correlationId()));
        log.info(
            "{} eventId={} eventType={} orderNumber={} cid={}",
            first ? "event.processed" : "event.deduplicated",
            eventId,
            eventType,
            orderNumber,
            correlationId);
      }
    } catch (Exception ex) {
      failureHandler.handle(message, channel, QUEUE, ex, eventId, correlationId);
      return;
    } finally {
      MDC.remove(MdcKeys.CORRELATION_ID);
    }
    channel.basicAck(message.getMessageProperties().getDeliveryTag(), false);
  }

  static boolean isPaymentEvent(String eventType) {
    return eventType != null
        && (eventType.equals("order.payment.authorized.v1")
            || eventType.equals("order.payment.rejected.v1")
            || eventType.equals("order.payment.authorized")
            || eventType.equals("order.payment.rejected"));
  }

  private static void validateRequired(String value, String field, int maxLength) {
    if (value == null || value.isBlank() || value.length() > maxLength) {
      throw new PermanentMessageException("invalid " + field);
    }
  }

  private static OffsetDateTime parseOccurredAt(String value) {
    try {
      return OffsetDateTime.parse(value);
    } catch (DateTimeParseException ignored) {
      return null;
    }
  }

  private void logSagaState(String orderNumber, String status, String cid) {
    sagaRepository
        .findByOrderNumber(orderNumber)
        .ifPresent(
            saga ->
                log.info(
                    "payment.event.processed orderNumber={} sagaStatus={} eventStatus={} cid={}",
                    orderNumber,
                    saga.getStatus(),
                    status,
                    cid));
  }
}
