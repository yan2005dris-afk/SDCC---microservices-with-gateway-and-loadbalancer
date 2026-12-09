package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;

import com.distribuidos.order.messaging.ConsumerFailureHandler;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rabbitmq.client.Channel;
import org.junit.jupiter.api.Test;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.annotation.RabbitListener;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.transaction.annotation.Transactional;

class PaymentEventConsumerWiringTest {

  private final ApplicationContextRunner runner =
      new ApplicationContextRunner()
          .withUserConfiguration(PaymentEventConsumer.class)
          .withBean(ObjectMapper.class)
          .withBean(IdempotentInboxService.class, () -> mock(IdempotentInboxService.class))
          .withBean(ConsumerFailureHandler.class, () -> mock(ConsumerFailureHandler.class))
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

  @Test
  void listenerUsesQueueConstantAndNoOuterTransaction() throws NoSuchMethodException {
    var listener = PaymentEventConsumer.class.getMethod("onMessage", Message.class, Channel.class);
    assertThat(listener.isAnnotationPresent(Transactional.class)).isFalse();
    assertThat(listener.getAnnotation(RabbitListener.class).queues())
        .containsExactly(PaymentEventConsumer.QUEUE);
  }
}
