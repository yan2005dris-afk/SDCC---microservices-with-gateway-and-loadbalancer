package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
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
                .isInstanceOf(GrpcFulfillmentStepClient.class));
  }

  @Test
  void legacyDisableFlagCannotSelectReadyStub() {
    runner
        .withPropertyValues("sdcc.fulfillment.enabled=false")
        .run(
            context -> {
              assertThat(context.getBean(FulfillmentStepClient.class))
                  .isInstanceOf(GrpcFulfillmentStepClient.class);
              assertThat(context).doesNotHaveBean(DefaultFulfillmentStepClient.class);
            });
  }

  @Test
  void grpcPropertiesBindFromApprovedNamespace() {
    runner
        .withPropertyValues(
            "sdcc.fulfillment.grpc.host=fulfillment-test",
            "sdcc.fulfillment.grpc.port=9091",
            "sdcc.fulfillment.grpc.deadline=2s")
        .run(
            context -> {
              FulfillmentClientProperties properties =
                  context.getBean(FulfillmentClientProperties.class);

              assertThat(properties.host()).isEqualTo("fulfillment-test");
              assertThat(properties.port()).isEqualTo(9091);
              assertThat(properties.deadline()).isEqualTo(Duration.ofSeconds(2));
            });
  }
}
