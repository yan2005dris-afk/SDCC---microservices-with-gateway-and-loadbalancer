package com.distribuidos.order.messaging;

import com.rabbitmq.client.Channel;
import java.io.IOException;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.amqp.core.Message;
import org.springframework.stereotype.Component;

@Component
public class ConsumerFailureHandler {

  private static final Logger log = LoggerFactory.getLogger(ConsumerFailureHandler.class);

  private final ConsumerFailureClassifier classifier;
  private final RetryRepublisher republisher;
  private final RetryProperties properties;

  public ConsumerFailureHandler(
      ConsumerFailureClassifier classifier,
      RetryRepublisher republisher,
      RetryProperties properties) {
    this.classifier = classifier;
    this.republisher = republisher;
    this.properties = properties;
  }

  public void handle(
      Message message,
      Channel channel,
      String sourceQueue,
      Throwable error,
      String eventId,
      String cid)
      throws IOException {
    long tag = message.getMessageProperties().getDeliveryTag();
    int count = MessageRetryHeaders.retryCount(message.getMessageProperties());
    String reason;
    if (!classifier.isTransient(error)) {
      reason = "permanent";
    } else if (count >= properties.getMaxRetries()) {
      reason = "retries_exhausted";
    } else {
      try {
        republisher.republish(message, sourceQueue, count + 1, error.toString());
      } catch (RuntimeException publishError) {
        deadLetter(channel, tag, eventId, cid, count, "retry_publish_failed", publishError);
        return;
      }
      log.warn(
          "event.retry.scheduled eventId={} attempt={}/{} cid={} error={}",
          eventId,
          count + 1,
          properties.getMaxRetries(),
          cid,
          error.toString());
      channel.basicAck(tag, false);
      return;
    }
    deadLetter(channel, tag, eventId, cid, count, reason, error);
  }

  private void deadLetter(
      Channel channel,
      long tag,
      String eventId,
      String cid,
      int count,
      String reason,
      Throwable error)
      throws IOException {
    channel.basicNack(tag, false, false);
    log.warn(
        "event.dead_lettered reason={} eventId={} attempts={} cid={} error={}",
        reason,
        eventId,
        count,
        cid,
        error.toString());
  }
}
