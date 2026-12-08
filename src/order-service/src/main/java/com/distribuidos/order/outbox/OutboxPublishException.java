package com.distribuidos.order.outbox;

/** Indica que un evento no obtuvo una confirmación publicable del broker. */
public class OutboxPublishException extends RuntimeException {

  public OutboxPublishException(String message) {
    super(message);
  }

  public OutboxPublishException(String message, Throwable cause) {
    super(message, cause);
  }
}
