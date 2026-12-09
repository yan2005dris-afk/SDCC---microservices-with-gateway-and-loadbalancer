package com.distribuidos.order.messaging;

public class PermanentMessageException extends RuntimeException {

  public PermanentMessageException(String message) {
    super(message);
  }
}
