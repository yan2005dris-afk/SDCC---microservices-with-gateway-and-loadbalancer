package com.distribuidos.order.messaging;

import java.time.Duration;
import java.util.UUID;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.rabbit.connection.CorrelationData;
import org.springframework.amqp.rabbit.core.RabbitTemplate;
import org.springframework.stereotype.Component;

@Component
public class ConfirmedRabbitSender {

  private final RabbitTemplate rabbitTemplate;

  public ConfirmedRabbitSender(RabbitTemplate rabbitTemplate) {
    this.rabbitTemplate = rabbitTemplate;
    this.rabbitTemplate.setMandatory(true);
  }

  public void send(String exchange, String routingKey, Message message, Duration timeout) {
    String messageId = message.getMessageProperties().getMessageId();
    CorrelationData data = new CorrelationData(UUID.randomUUID().toString());
    CorrelationData.Confirm confirm;
    try {
      rabbitTemplate.send(exchange, routingKey, message, data);
      confirm = data.getFuture().get(timeout.toMillis(), TimeUnit.MILLISECONDS);
    } catch (InterruptedException exception) {
      Thread.currentThread().interrupt();
      throw new IllegalStateException("Interrupted waiting for confirm of " + messageId, exception);
    } catch (TimeoutException exception) {
      throw new IllegalStateException("RabbitMQ confirm timed out for " + messageId, exception);
    } catch (ExecutionException | RuntimeException exception) {
      throw new IllegalStateException("RabbitMQ publish failed for " + messageId, exception);
    }
    if (data.getReturned() != null) {
      throw new IllegalStateException("RabbitMQ returned unroutable event " + messageId);
    }
    if (confirm == null || !confirm.isAck()) {
      throw new IllegalStateException("RabbitMQ publisher confirm NACK for " + messageId);
    }
  }
}
