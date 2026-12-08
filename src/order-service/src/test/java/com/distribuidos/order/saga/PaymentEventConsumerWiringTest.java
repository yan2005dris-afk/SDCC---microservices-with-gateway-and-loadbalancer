package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import com.distribuidos.order.repository.InboxProcessedEventRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;

class PaymentEventConsumerWiringTest {

  private final ApplicationContextRunner runner =
      new ApplicationContextRunner()
          .withUserConfiguration(PaymentEventConsumer.class)
          .withBean(ObjectMapper.class)
          .withBean(
              InboxProcessedEventRepository.class, () -> mock(InboxProcessedEventRepository.class))
          .withBean(OrderSagaRepository.class, () -> mock(OrderSagaRepository.class));

  @Test
  void enabledByDefault() {
    runner.run(context -> assertThat(context).hasSingleBean(PaymentEventConsumer.class));
  }

  @Test
  void disabledByProperty() {
    runner
        .withPropertyValues("sdcc.payment.events.enabled=false")
        .run(context -> assertThat(context).doesNotHaveBean(PaymentEventConsumer.class));
  }
}
