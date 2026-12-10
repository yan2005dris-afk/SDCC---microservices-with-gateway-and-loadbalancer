package com.distribuidos.order.monitoring;

import com.distribuidos.order.dto.OrderSagaResponse;
import java.math.BigDecimal;
import java.time.OffsetDateTime;
import java.util.List;

/**
 * Historial completo de un proceso identificado por {@code correlationId}: estado actual,
 * transiciones persistidas, eventos Outbox/Inbox y mensajes muertos asociados.
 *
 * @param correlationId identificador consultado.
 * @param found indica si algo se encontró para la correlación.
 * @param sagas Sagas actuales con esa correlación.
 * @param orders pedidos asociados.
 * @param transitions transiciones en orden cronológico.
 * @param outboxEvents eventos del Outbox con sus reintentos.
 * @param inboxEvents eventos procesados idempotentemente.
 * @param dlqMessages mensajes en la DLQ que comparten la correlación.
 * @param warnings comprobaciones que no se pudieron completar.
 */
public record CorrelationHistory(
    String correlationId,
    boolean found,
    List<OrderSagaResponse> sagas,
    List<OrderSummary> orders,
    List<TransitionEntry> transitions,
    List<OutboxEntry> outboxEvents,
    List<InboxEntry> inboxEvents,
    List<DlqEntry> dlqMessages,
    List<String> warnings) {

  /** Resumen del pedido asociado. */
  public record OrderSummary(
      Long id,
      String orderNumber,
      String customerName,
      String status,
      BigDecimal totalAmount,
      OffsetDateTime createdAt) {}

  /** Una transición persistida de la Saga. */
  public record TransitionEntry(
      Long id,
      String orderNumber,
      String status,
      String currentStep,
      String failureReason,
      OffsetDateTime createdAt) {}

  /** Un evento del Outbox transaccional con su contador de reintentos. */
  public record OutboxEntry(
      Long id,
      String eventType,
      String routingKey,
      String status,
      int retryCount,
      OffsetDateTime createdAt,
      OffsetDateTime publishedAt) {}

  /** Un evento ya procesado por un consumidor idempotente. */
  public record InboxEntry(
      Long id, String eventType, String consumerName, OffsetDateTime processedAt) {}

  /** Un mensaje de la cola de mensajes muertos. */
  public record DlqEntry(String routingKey, String correlationId, String reason) {}
}
