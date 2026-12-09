package com.distribuidos.order.messaging;

import org.springframework.amqp.core.MessageProperties;

public final class MessageRetryHeaders {

  public static final String RETRY_COUNT = "x-retry-count";
  public static final String LAST_ERROR = "x-last-error";

  private MessageRetryHeaders() {}

  public static int retryCount(MessageProperties properties) {
    Object value = properties.getHeaders().get(RETRY_COUNT);
    if (value instanceof Integer || value instanceof Long || value instanceof String) {
      try {
        return Math.max(0, Integer.parseInt(value.toString()));
      } catch (NumberFormatException ignored) {
        return 0;
      }
    }
    return 0;
  }
}
