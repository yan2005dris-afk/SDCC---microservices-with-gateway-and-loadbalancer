package com.distribuidos.order.saga;

/**
 * Datos de un evento de dominio que se persistirá en Outbox junto con una transición de Saga.
 *
 * @param eventType nombre lógico del evento (ej. {@code order.inventory.reserved}).
 * @param routingKey clave de enrutamiento en RabbitMQ (ej. {@code order.inventory.reserved.v1}).
 * @param payloadJson cuerpo JSON serializado del evento.
 */
public record OutboxMessage(String eventType, String routingKey, String payloadJson) {}
