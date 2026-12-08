package com.distribuidos.order.saga;

/** El servicio de fulfillment no respondió a tiempo o está indisponible. */
public class FulfillmentUnavailableException extends RuntimeException {

  public FulfillmentUnavailableException(String message, Throwable cause) {
    super(message, cause);
  }
}
