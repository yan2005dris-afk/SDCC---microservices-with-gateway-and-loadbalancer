package com.distribuidos.order.messaging;

import com.distribuidos.order.datasource.TransientConnectionFailures;
import com.fasterxml.jackson.core.JsonProcessingException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.TransientDataAccessException;
import org.springframework.stereotype.Component;

@Component
public class ConsumerFailureClassifier {

  /**
   * Un mensaje se reintenta salvo que una causa marcada lo haga permanente. Todo lo demás —
   * fallos de conexión/BD explícitos o no clasificados — es transitorio por defecto (ver plan
   * §1.3): se reintenta un número limitado de veces y termina en DLQ si persiste.
   */
  public boolean isTransient(Throwable error) {
    Throwable current = error;
    for (int depth = 0; current != null && depth < 16; depth++, current = current.getCause()) {
      if (current instanceof PermanentMessageException
          || current instanceof JsonProcessingException
          || current instanceof IllegalArgumentException
          || current instanceof DataIntegrityViolationException) {
        return false;
      }
    }
    if (TransientConnectionFailures.isTransient(error)) {
      return true;
    }
    current = error;
    for (int depth = 0; current != null && depth < 16; depth++, current = current.getCause()) {
      if (current instanceof TransientDataAccessException) {
        return true;
      }
    }
    return true;
  }
}
