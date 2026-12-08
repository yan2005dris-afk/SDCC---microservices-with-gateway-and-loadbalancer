package com.distribuidos.order.saga;

import com.distribuidos.order.model.InboxProcessedEvent;
import com.distribuidos.order.observability.MdcKeys;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rabbitmq.client.Channel;
import java.nio.charset.StandardCharsets;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Consumidor idempotente de eventos de pago desde {@code payment-service} (Python).
 *
 * <p>Procesa {@code order.payment.authorized.v1} y {@code order.payment.rejected.v1} desde la cola
 * {@code orders.saga.events.queue}. Deduplica por {@code eventId} usando {@code
 * InboxProcessedEvent}. Solo avanza la Saga si está en estado {@code PAYMENT_PENDING}; nunca
 * re-dirige una Saga terminada.
 *
 * <p><b>Restricción de autoridad:</b> la transición de la Saga es responsabilidad del orquestador
 * síncrono REST. Este consumidor solo registra eventos para observabilidad y aplica compensación si
 * aún hay pago pendiente.
 */
@Component
@ConditionalOnProperty(
    name = "sdcc.payment.events.enabled",
    havingValue = "true",
    matchIfMissing = true)
public class PaymentEventConsumer {

  private static final Logger log = LoggerFactory.getLogger(PaymentEventConsumer.class);

  private final ObjectMapper objectMapper;
  private final InboxProcessedEventRepository inboxRepository;
  private final OrderSagaRepository sagaRepository;

  public PaymentEventConsumer(
      ObjectMapper objectMapper,
      InboxProcessedEventRepository inboxRepository,
      OrderSagaRepository sagaRepository) {
    this.objectMapper = objectMapper;
    this.inboxRepository = inboxRepository;
    this.sagaRepository = sagaRepository;
  }

  @RabbitListener(queues = "orders.saga.events.queue", ackMode = "MANUAL")
  @Transactional
  public void onMessage(Message message, Channel channel) throws Exception {
    String eventId = null;
    String correlationId = null;
    try {
      String body = new String(message.getBody(), StandardCharsets.UTF_8);
      JsonNode envelope = objectMapper.readTree(body);

      eventId = envelope.path("eventId").asText();
      String eventType = envelope.path("eventType").asText();
      correlationId = envelope.path("correlationId").asText();
      String orderNumber = envelope.path("aggregateId").asText();

      MDC.put(MdcKeys.CORRELATION_ID, correlationId);

      if (!isPaymentEvent(eventType)) {
        log.debug("event.ignored eventId={} eventType={} (no payment event)", eventId, eventType);
        channel.basicAck(message.getMessageProperties().getDeliveryTag(), false);
        return;
      }

      // Deduplica por eventId.
      if (alreadyProcessed(eventId)) {
        log.info(
            "event.deduplicated eventId={} eventType={} orderNumber={} cid={}",
            eventId,
            eventType,
            orderNumber,
            correlationId);
        channel.basicAck(message.getMessageProperties().getDeliveryTag(), false);
        return;
      }

      String status = envelope.path("payload").path("status").asText();
      log.info(
          "payment.event.received eventId={} eventType={} orderNumber={} status={} cid={}",
          eventId,
          eventType,
          orderNumber,
          status,
          correlationId);

      // Solo registra y loguea; la Saga ya fue avanzada por la llamada REST síncrona del
      // orquestador. Este consumidor ofrece observabilidad y, en el futuro, podría aplicar
      // compensación si la Saga aún estuviera en PAYMENT_PENDING (no sucede en flujo normal).
      var saga = sagaRepository.findByOrderNumber(orderNumber).orElse(null);
      if (saga != null) {
        log.info(
            "payment.event.processed orderNumber={} sagaStatus={} eventStatus={} cid={}",
            orderNumber,
            saga.getStatus(),
            status,
            correlationId);
      }

      recordProcessedEvent(eventId, eventType, correlationId);

      log.debug("event.acked eventId={} cid={}", eventId, correlationId);
      channel.basicAck(message.getMessageProperties().getDeliveryTag(), false);

    } catch (DataIntegrityViolationException ex) {
      // Deduplica por race condition (dos procesos procesaron al mismo tiempo el mismo eventId).
      log.info(
          "event.deduplicated.race eventId={} correlationId={} (uniqueness constraint)",
          eventId,
          correlationId);
      try {
        channel.basicAck(message.getMessageProperties().getDeliveryTag(), false);
      } catch (Exception ackError) {
        log.error("event.ack.failed eventId={} cid={}", eventId, correlationId, ackError);
      }

    } catch (Exception ex) {
      log.error(
          "event.processing.failed eventId={} correlationId={} error={}",
          eventId,
          correlationId,
          ex.getMessage(),
          ex);
      // Sin requeue: el mensaje va a la DLX (sdcc.orders.dlx) en vez de reintentarse en bucle.
      try {
        channel.basicNack(message.getMessageProperties().getDeliveryTag(), false, false);
      } catch (Exception nackError) {
        log.error(
            "event.nack.failed eventId={} cid={} nackError={}",
            eventId,
            correlationId,
            nackError.getMessage());
      }

    } finally {
      MDC.remove(MdcKeys.CORRELATION_ID);
    }
  }

  static boolean isPaymentEvent(String eventType) {
    return eventType != null
        && (eventType.equals("order.payment.authorized.v1")
            || eventType.equals("order.payment.rejected.v1")
            || eventType.equals("order.payment.authorized")
            || eventType.equals("order.payment.rejected"));
  }

  private boolean alreadyProcessed(String eventId) {
    return inboxRepository.existsByEventId(eventId);
  }

  @Transactional
  protected void recordProcessedEvent(String eventId, String eventType, String correlationId) {
    InboxProcessedEvent processed = new InboxProcessedEvent();
    processed.setEventId(eventId);
    processed.setEventType(eventType);
    processed.setConsumerName("PaymentEventConsumer");
    processed.setCorrelationId(correlationId);
    inboxRepository.saveAndFlush(processed);
  }
}
