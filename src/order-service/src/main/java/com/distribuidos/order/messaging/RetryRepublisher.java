package com.distribuidos.order.messaging;

import com.distribuidos.order.outbox.OutboxProperties;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageDeliveryMode;
import org.springframework.amqp.core.MessageProperties;
import org.springframework.stereotype.Component;

@Component
public class RetryRepublisher {

  private final ConfirmedRabbitSender sender;
  private final RetryProperties retryProperties;
  private final OutboxProperties outboxProperties;

  public RetryRepublisher(
      ConfirmedRabbitSender sender,
      RetryProperties retryProperties,
      OutboxProperties outboxProperties) {
    this.sender = sender;
    this.retryProperties = retryProperties;
    this.outboxProperties = outboxProperties;
  }

  public void republish(Message original, String sourceQueue, int nextRetryCount, String error) {
    MessageProperties received = original.getMessageProperties();
    MessageProperties properties = new MessageProperties();
    properties.setMessageId(received.getMessageId());
    properties.setCorrelationId(received.getCorrelationId());
    properties.setContentType(received.getContentType());
    properties.setContentEncoding(received.getContentEncoding());
    properties.setTimestamp(received.getTimestamp());
    properties.setDeliveryMode(MessageDeliveryMode.PERSISTENT);
    properties.getHeaders().putAll(received.getHeaders());
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, nextRetryCount);
    int errorLength = Math.min(256, error.codePointCount(0, error.length()));
    properties.setHeader(
        MessageRetryHeaders.LAST_ERROR,
        error.substring(0, error.offsetByCodePoints(0, errorLength)));
    sender.send(
        retryProperties.getExchange(),
        sourceQueue,
        new Message(original.getBody(), properties),
        outboxProperties.getConfirmTimeout());
  }
}
