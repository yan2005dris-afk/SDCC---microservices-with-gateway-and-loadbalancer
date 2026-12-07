package com.distribuidos.order.dto;

import com.distribuidos.order.model.OrderSaga;
import java.time.OffsetDateTime;

/**
 * Vista pública del estado de una Saga de pedido.
 *
 * @param orderNumber número de pedido.
 * @param status estado actual de la Saga.
 * @param currentStep paso actual ejecutado o en curso.
 * @param correlationId identificador de correlación de la petición.
 * @param failureReason motivo del fallo o compensación, si aplica.
 * @param terminal indica si la Saga alcanzó un estado terminal.
 * @param createdAt fecha de creación.
 * @param updatedAt fecha de última actualización.
 */
public record OrderSagaResponse(
    String orderNumber,
    String status,
    String currentStep,
    String correlationId,
    String failureReason,
    boolean terminal,
    OffsetDateTime createdAt,
    OffsetDateTime updatedAt) {

  /**
   * Construye la respuesta a partir de la entidad {@link OrderSaga}.
   *
   * @param saga entidad persistida.
   * @return representación DTO.
   */
  public static OrderSagaResponse from(OrderSaga saga) {
    return new OrderSagaResponse(
        saga.getOrderNumber(),
        saga.getStatus().name(),
        saga.getCurrentStep(),
        saga.getCorrelationId(),
        saga.getFailureReason(),
        saga.getStatus().isTerminal(),
        saga.getCreatedAt(),
        saga.getUpdatedAt());
  }
}
