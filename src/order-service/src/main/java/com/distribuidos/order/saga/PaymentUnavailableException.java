package com.distribuidos.order.saga;

/** El servicio de pagos no respondió a tiempo o devolvió un error no recuperable. */
public class PaymentUnavailableException extends RuntimeException {

  public PaymentUnavailableException(String message, Throwable cause) {
    super(message, cause);
  }
}
