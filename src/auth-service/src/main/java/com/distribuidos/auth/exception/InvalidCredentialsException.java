package com.distribuidos.auth.exception;

/** Credenciales de login inválidas (correo desconocido o contraseña incorrecta). */
public class InvalidCredentialsException extends RuntimeException {

  public InvalidCredentialsException() {
    super("Credenciales inválidas");
  }
}
