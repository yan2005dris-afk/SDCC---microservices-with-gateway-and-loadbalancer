package com.distribuidos.order.messaging;

import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;

import java.time.Duration;
import org.junit.jupiter.api.Test;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageProperties;
import org.springframework.amqp.core.ReturnedMessage;
import org.springframework.amqp.rabbit.connection.CorrelationData;
import org.springframework.amqp.rabbit.core.RabbitTemplate;

class ConfirmedRabbitSenderTest {

  private final RabbitTemplate template = mock(RabbitTemplate.class);
  private final ConfirmedRabbitSender sender = new ConfirmedRabbitSender(template);
  private final Message message = new Message(new byte[0], new MessageProperties());

  @Test
  void acceptsAck() {
    confirm(true, false);
    sender.send("exchange", "source", message, Duration.ofSeconds(1));
    verify(template).setMandatory(true);
  }

  @Test
  void rejectsNegativeConfirm() {
    confirm(false, false);
    assertThatThrownBy(() -> sender.send("exchange", "source", message, Duration.ofSeconds(1)))
        .isInstanceOf(IllegalStateException.class)
        .hasMessageContaining("NACK");
  }

  @Test
  void rejectsReturnedMessageEvenWhenBrokerAcks() {
    confirm(true, true);
    assertThatThrownBy(() -> sender.send("exchange", "source", message, Duration.ofSeconds(1)))
        .isInstanceOf(IllegalStateException.class)
        .hasMessageContaining("unroutable");
  }

  @Test
  void rejectsConfirmTimeout() {
    assertThatThrownBy(() -> sender.send("exchange", "source", message, Duration.ofMillis(1)))
        .isInstanceOf(IllegalStateException.class)
        .hasMessageContaining("timed out");
  }

  private void confirm(boolean ack, boolean returned) {
    doAnswer(
            invocation -> {
              CorrelationData correlation = invocation.getArgument(3);
              if (returned) {
                correlation.setReturned(
                    new ReturnedMessage(message, 312, "NO_ROUTE", "exchange", "source"));
              }
              correlation.getFuture().complete(new CorrelationData.Confirm(ack, null));
              return null;
            })
        .when(template)
        .send(eq("exchange"), eq("source"), eq(message), any(CorrelationData.class));
  }
}
