package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

class FulfillmentClientWiringTest {

  private final ApplicationContextRunner runner =
      new ApplicationContextRunner()
          .withUserConfiguration(FulfillmentClientConfig.class, SagaClientsConfig.class);

  @Test
  void grpcAdapterByDefault() {
    runner.run(
        context ->
            assertThat(context.getBean(FulfillmentStepClient.class))
                .isInstanceOf(FulfillmentGrpcStepClient.class));
  }

  @Test
  void stubWhenDisabled() {
    runner
        .withPropertyValues("sdcc.fulfillment.enabled=false")
        .run(
            context ->
                assertThat(context.getBean(FulfillmentStepClient.class))
                    .isInstanceOf(DefaultFulfillmentStepClient.class));
  }
}
