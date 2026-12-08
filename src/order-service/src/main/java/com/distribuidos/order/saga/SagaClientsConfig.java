package com.distribuidos.order.saga;

import org.springframework.boot.autoconfigure.condition.ConditionalOnMissingBean;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** Registra implementaciones por defecto para los pasos externos de la Saga. */
@Configuration
public class SagaClientsConfig {

  /**
   * Cliente de pagos simulado, solo cuando el adaptador REST real está deshabilitado.
   *
   * @return implementación por defecto.
   */
  @Bean
  @ConditionalOnProperty(name = "sdcc.payment.enabled", havingValue = "false")
  public PaymentStepClient defaultPaymentStepClient() {
    return new DefaultPaymentStepClient();
  }

  /**
   * Cliente de preparación por defecto si no existe un adaptador dedicado.
   *
   * @return implementación por defecto.
   */
  @Bean
  @ConditionalOnMissingBean(FulfillmentStepClient.class)
  public FulfillmentStepClient defaultFulfillmentStepClient() {
    return new DefaultFulfillmentStepClient();
  }
}
