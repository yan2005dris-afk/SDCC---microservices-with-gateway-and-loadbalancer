package com.distribuidos.order.saga;

import java.math.BigDecimal;
import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.stereotype.Component;

/**
 * Implementación por defecto de {@link PaymentStepClient} mientras {@code payment-service} se
 * integra en su propio servicio.
 */
@Component
@ConditionalOnMissingBean(PaymentStepClient.class)
public class DefaultPaymentStepClient implements PaymentStepClient {

  @Override
  public PaymentResult authorize(
      String orderNumber, String customerEmail, BigDecimal amount, String correlationId) {
    return new PaymentResult("pay-" + orderNumber, "AUTHORIZED");
  }
}
