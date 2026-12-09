package com.distribuidos.order.messaging;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.springframework.amqp.core.MessageProperties;

class MessageRetryHeadersTest {

  @Test
  void retryCount_parsesIntegerLongStringAndDefaultsToZero() {
    var properties = new MessageProperties();
    assertThat(MessageRetryHeaders.retryCount(properties)).isZero();
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, 1);
    assertThat(MessageRetryHeaders.retryCount(properties)).isEqualTo(1);
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, 2L);
    assertThat(MessageRetryHeaders.retryCount(properties)).isEqualTo(2);
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, "3");
    assertThat(MessageRetryHeaders.retryCount(properties)).isEqualTo(3);
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, "-1");
    assertThat(MessageRetryHeaders.retryCount(properties)).isZero();
    properties.setHeader(MessageRetryHeaders.RETRY_COUNT, "invalid");
    assertThat(MessageRetryHeaders.retryCount(properties)).isZero();
  }
}
