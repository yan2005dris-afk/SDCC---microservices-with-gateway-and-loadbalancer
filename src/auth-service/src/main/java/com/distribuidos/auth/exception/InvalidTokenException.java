package com.distribuidos.auth.exception;

/** Token JWT ausente, mal formado, alterado o expirado. */
public class InvalidTokenException extends RuntimeException {

  public InvalidTokenException() {
    super("Token inválido o expirado");
  }

  public InvalidTokenException(String message, Throwable cause) {
    super(message, cause);
  }
}
