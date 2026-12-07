package com.distribuidos.order.model;

/** Estado de publicación de un evento en la tabla Outbox. */
public enum OutboxStatus {
  PENDING,
  PUBLISHED,
  FAILED
}
