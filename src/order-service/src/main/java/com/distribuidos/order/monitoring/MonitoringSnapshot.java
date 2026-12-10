package com.distribuidos.order.monitoring;

import java.time.OffsetDateTime;
import java.util.List;
import java.util.Map;

/**
 * Instantánea del estado observable del sistema distribuido.
 *
 * @param generatedAt momento de la consulta.
 * @param services disponibilidad de cada servicio o instancia.
 * @param processes cantidades de pedidos y Sagas por estado.
 * @param queues estado de las colas de RabbitMQ.
 * @param queueTotals totales de mensajes pendientes y en la DLQ.
 */
public record MonitoringSnapshot(
    OffsetDateTime generatedAt,
    List<ServiceStatus> services,
    ProcessCounts processes,
    List<QueueStatus> queues,
    QueueTotals queueTotals) {

  /**
   * Disponibilidad de un servicio real.
   *
   * @param name nombre lógico (por ejemplo {@code payment-service}).
   * @param kind tecnología: {@code JAVA}, {@code PYTHON}, {@code GO} o {@code BROKER}.
   * @param instance instancia concreta consultada.
   * @param status {@code UP}, {@code DOWN} o {@code UNKNOWN}.
   * @param latencyMs latencia de la comprobación, si se midió.
   * @param detail motivo o dato observado.
   */
  public record ServiceStatus(
      String name, String kind, String instance, String status, Long latencyMs, String detail) {}

  /**
   * Agregados de procesos.
   *
   * @param orders pedidos por estado.
   * @param sagas Sagas por estado.
   */
  public record ProcessCounts(Map<String, Long> orders, Map<String, Long> sagas) {}

  /**
   * Profundidad de una cola.
   *
   * @param name nombre de la cola.
   * @param messages mensajes totales.
   * @param messagesReady listos para consumir.
   * @param messagesUnacknowledged entregados sin confirmar.
   * @param consumers consumidores conectados.
   */
  public record QueueStatus(
      String name, long messages, long messagesReady, long messagesUnacknowledged, int consumers) {}

  /**
   * Totales de mensajería.
   *
   * @param pending mensajes pendientes en colas de negocio.
   * @param dlq mensajes en la cola de mensajes muertos.
   */
  public record QueueTotals(long pending, long dlq) {}
}
