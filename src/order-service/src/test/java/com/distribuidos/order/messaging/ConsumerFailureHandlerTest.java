package com.distribuidos.order.messaging;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.verifyNoMoreInteractions;

import com.rabbitmq.client.Channel;
import org.junit.jupiter.api.Test;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageProperties;

class ConsumerFailureHandlerTest {

  private static final String QUEUE = "orders.saga.events.queue";
  private static final long TAG = 10;
  private final Channel channel = mock(Channel.class);
  private final RetryRepublisher publisher = mock(RetryRepublisher.class);
  private final ConsumerFailureHandler handler =
      new ConsumerFailureHandler(new ConsumerFailureClassifier(), publisher, new RetryProperties());

  @Test
  void permanentError_nacksWithoutRequeue_andDoesNotRepublish() throws Exception {
    handler.handle(
        message(0), channel, QUEUE, new PermanentMessageException("invalid"), "id", "cid");
    verifyNoInteractions(publisher);
    verify(channel).basicNack(TAG, false, false);
    verifyNoMoreInteractions(channel);
  }

  @Test
  void transientError_firstAttempt_republishesWithRetryCount1_thenAcks() throws Exception {
    var delivery = message(0);
    var error = new RuntimeException("offline");
    handler.handle(delivery, channel, QUEUE, error, "id", "cid");
    var order = inOrder(publisher, channel);
    order.verify(publisher).republish(delivery, QUEUE, 1, error.toString());
    order.verify(channel).basicAck(TAG, false);
    verifyNoMoreInteractions(publisher, channel);
  }

  @Test
  void transientError_atMaxRetries_nacksToDlq() throws Exception {
    handler.handle(message(3), channel, QUEUE, new RuntimeException("offline"), "id", "cid");
    verifyNoInteractions(publisher);
    verify(channel).basicNack(TAG, false, false);
    verifyNoMoreInteractions(channel);
  }

  @Test
  void republishFails_nacksToDlq_neverRequeues() throws Exception {
    doThrow(new IllegalStateException("unroutable"))
        .when(publisher)
        .republish(any(), anyString(), anyInt(), anyString());
    var delivery = message(0);
    var error = new RuntimeException("offline");
    handler.handle(delivery, channel, QUEUE, error, "id", "cid");
    var order = inOrder(publisher, channel);
    order.verify(publisher).republish(delivery, QUEUE, 1, error.toString());
    order.verify(channel).basicNack(TAG, false, false);
    verifyNoMoreInteractions(channel);
  }

  private Message message(int count) {
    var properties = new MessageProperties();
    properties.setDeliveryTag(TAG);
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, count);
    return new Message(new byte[0], properties);
  }
}
