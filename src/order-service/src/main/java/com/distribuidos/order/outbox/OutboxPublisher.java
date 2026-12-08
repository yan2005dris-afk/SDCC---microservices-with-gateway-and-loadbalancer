package com.distribuidos.order.outbox;

import com.distribuidos.order.model.OutboxEvent;

/** Publica un evento Outbox y retorna solo cuando el broker confirmó su recepción. */
public interface OutboxPublisher {

  void publish(OutboxEvent event);
}
