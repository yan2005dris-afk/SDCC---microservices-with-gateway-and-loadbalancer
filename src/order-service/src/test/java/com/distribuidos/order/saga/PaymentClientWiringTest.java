package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

class PaymentClientWiringTest {

  private final ApplicationContextRunner runner =
      new ApplicationContextRunner()
          .withUserConfiguration(PaymentClientConfig.class, SagaClientsConfig.class)
          .withBean(ObjectMapper.class);

  @Test
  void realAdapterByDefault() {
    runner.run(
        context ->
            assertThat(context.getBean(PaymentStepClient.class))
                .isInstanceOf(RestPaymentStepClient.class));
  }

  @Test
  void stubWhenDisabled() {
    runner
        .withPropertyValues("sdcc.payment.enabled=false")
        .run(
            context ->
                assertThat(context.getBean(PaymentStepClient.class))
                    .isInstanceOf(DefaultPaymentStepClient.class));
  }
}
