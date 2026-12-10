package com.distribuidos.order.monitoring;

import com.distribuidos.order.model.OrderSagaTransition;
import com.distribuidos.order.saga.SagaStatus;
import java.time.OffsetDateTime;

/**
 * Evento SSE de una transición de Saga.
 *
 * @param id identificador de la transición (se usa como {@code Last-Event-ID}).
 * @param orderNumber número de pedido.
 * @param correlationId identificador de correlación del proceso.
 * @param status estado alcanzado.
 * @param currentStep paso ejecutado.
 * @param failureReason motivo de fallo o compensación.
 * @param terminal indica si el estado es terminal.
 * @param createdAt momento de la transición.
 */
public record SagaTransitionEvent(
    Long id,
    String orderNumber,
    String correlationId,
    String status,
    String currentStep,
    String failureReason,
    boolean terminal,
    OffsetDateTime createdAt) {

  /**
   * Construye el evento desde la fila persistida.
   *
   * @param transition fila de la tabla de transiciones.
   * @return evento serializable.
   */
  public static SagaTransitionEvent from(OrderSagaTransition transition) {
    return new SagaTransitionEvent(
        transition.getId(),
        transition.getOrderNumber(),
        transition.getCorrelationId(),
        transition.getStatus(),
        transition.getCurrentStep(),
        transition.getFailureReason(),
        isTerminal(transition.getStatus()),
        transition.getCreatedAt());
  }

  private static boolean isTerminal(String status) {
    try {
      return SagaStatus.valueOf(status).isTerminal();
    } catch (IllegalArgumentException | NullPointerException ex) {
      return false;
    }
  }
}
