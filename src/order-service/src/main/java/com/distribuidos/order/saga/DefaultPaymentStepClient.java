package com.distribuidos.order.saga;

import java.math.BigDecimal;

/**
 * Implementación por defecto de {@link PaymentStepClient} mientras {@code payment-service} se
 * integra en su propio servicio.
 */
public class DefaultPaymentStepClient implements PaymentStepClient {

  @Override
  public PaymentResult authorize(
      String orderNumber, String customerEmail, BigDecimal amount, String correlationId) {
    return new PaymentResult("pay-" + orderNumber, "AUTHORIZED");
  }
}
