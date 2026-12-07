package com.distribuidos.order.saga;

/** Estados posibles de la Saga de creación de pedidos en {@code order-service}. */
public enum SagaStatus {
  STARTED(false),
  INVENTORY_RESERVED(false),
  PAYMENT_PENDING(false),
  PAYMENT_AUTHORIZED(false),
  FULFILLMENT_PENDING(false),
  COMPLETED(true),
  COMPENSATING(false),
  COMPENSATED(true),
  FAILED(true);

  private final boolean terminal;

  SagaStatus(boolean terminal) {
    this.terminal = terminal;
  }

  /**
   * Indica si el estado es terminal (no admite más transiciones de negocio).
   *
   * @return {@code true} si es terminal.
   */
  public boolean isTerminal() {
    return terminal;
  }
}
