package com.distribuidos.order.saga;

import java.math.BigDecimal;

/** Puerto de integración hacia {@code payment-service} (Python REST). */
public interface PaymentStepClient {

  /**
   * Solicita autorización de pago para un pedido.
   *
   * @param orderNumber número de pedido.
   * @param customerEmail correo del cliente.
   * @param amount monto total autoritativo.
   * @param correlationId identificador de correlación.
   * @return resultado de autorización.
   * @throws SagaStepRejectedException si el pago es rechazado o falla.
   */
  PaymentResult authorize(
      String orderNumber, String customerEmail, BigDecimal amount, String correlationId);

  /**
   * Resultado de autorización de pago.
   *
   * @param paymentId identificador de pago.
   * @param status estado del pago.
   */
  record PaymentResult(String paymentId, String status) {}
}
