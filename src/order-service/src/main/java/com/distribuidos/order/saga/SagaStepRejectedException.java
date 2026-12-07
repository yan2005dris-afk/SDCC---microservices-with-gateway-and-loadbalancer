package com.distribuidos.order.saga;

/** Excepción lanzada cuando un paso de la Saga falla o es rechazado después de reservar stock. */
public class SagaStepRejectedException extends RuntimeException {

  private final String orderNumber;
  private final String sagaStatus;

  /**
   * Crea la excepción con el estado final de la Saga tras compensar.
   *
   * @param orderNumber número de pedido.
   * @param sagaStatus estado resultante de la Saga (ej. {@code COMPENSATED}).
   * @param message motivo del rechazo o fallo.
   */
  public SagaStepRejectedException(String orderNumber, String sagaStatus, String message) {
    super(message);
    this.orderNumber = orderNumber;
    this.sagaStatus = sagaStatus;
  }

  /**
   * Crea la excepción preservando la causa original.
   *
   * @param orderNumber número de pedido.
   * @param sagaStatus estado resultante de la Saga.
   * @param message motivo del rechazo o fallo.
   * @param cause causa original.
   */
  public SagaStepRejectedException(
      String orderNumber, String sagaStatus, String message, Throwable cause) {
    super(message, cause);
    this.orderNumber = orderNumber;
    this.sagaStatus = sagaStatus;
  }

  public String orderNumber() {
    return orderNumber;
  }

  public String sagaStatus() {
    return sagaStatus;
  }
}
