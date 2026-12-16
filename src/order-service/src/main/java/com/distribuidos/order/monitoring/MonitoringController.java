package com.distribuidos.order.monitoring;

import jakarta.servlet.http.HttpServletResponse;
import java.time.OffsetDateTime;
import java.time.ZoneOffset;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/**
 * API de observabilidad del sistema: snapshot del estado real, historial por correlación y stream
 * SSE de transiciones. Se expone a través de {@code /api/orders/**} en el gateway.
 */
@RestController
@RequestMapping("/api/orders")
public class MonitoringController {

  private static final String HEADER_LAST_EVENT_ID = "Last-Event-ID";

  private final AvailabilityService availabilityService;
  private final ProcessMetricsService processMetricsService;
  private final CorrelationHistoryService correlationHistoryService;
  private final SagaEventStreamService streamService;

  /**
   * Crea el controlador de monitoreo.
   *
   * @param availabilityService disponibilidad de servicios y colas.
   * @param processMetricsService agregados de procesos.
   * @param correlationHistoryService historial por correlación.
   * @param streamService stream SSE de transiciones.
   */
  public MonitoringController(
      AvailabilityService availabilityService,
      ProcessMetricsService processMetricsService,
      CorrelationHistoryService correlationHistoryService,
      SagaEventStreamService streamService) {
    this.availabilityService = availabilityService;
    this.processMetricsService = processMetricsService;
    this.correlationHistoryService = correlationHistoryService;
    this.streamService = streamService;
  }

  /**
   * Estado consolidado del sistema.
   *
   * @return disponibilidad, procesos por estado y colas.
   */
  @GetMapping("/monitoring/snapshot")
  public MonitoringSnapshot snapshot() {
    AvailabilityService.AvailabilityResult availability = availabilityService.checkAll();
    return new MonitoringSnapshot(
        OffsetDateTime.now(ZoneOffset.UTC),
        availability.services(),
        processMetricsService.counts(),
        availability.queues(),
        availability.queueTotals());
  }

  /**
   * Historial de un proceso por su identificador de correlación.
   *
   * @param correlationId identificador de correlación.
   * @return transiciones, eventos, reintentos y mensajes muertos asociados.
   */
  @GetMapping("/monitoring/correlations/{correlationId}")
  public CorrelationHistory correlation(@PathVariable String correlationId) {
    return correlationHistoryService.find(correlationId);
  }

  /**
   * Stream SSE global de transiciones.
   *
   * @param lastEventId último evento recibido por el cliente, si reconecta.
   * @param response respuesta HTTP para fijar cabeceras de streaming.
   * @return emisor SSE.
   */
  @GetMapping(value = "/monitoring/stream", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
  public SseEmitter globalStream(
      @RequestHeader(value = HEADER_LAST_EVENT_ID, required = false) String lastEventId,
      HttpServletResponse response) {
    prepare(response);
    return streamService.subscribeGlobal(parseEventId(lastEventId));
  }

  /**
   * Stream SSE de las transiciones de un pedido.
   *
   * @param orderNumber número de pedido.
   * @param lastEventId último evento recibido por el cliente, si reconecta.
   * @param response respuesta HTTP para fijar cabeceras de streaming.
   * @return emisor SSE.
   */
  @GetMapping(value = "/{orderNumber}/saga/stream", produces = MediaType.TEXT_EVENT_STREAM_VALUE)
  public SseEmitter orderStream(
      @PathVariable String orderNumber,
      @RequestHeader(value = HEADER_LAST_EVENT_ID, required = false) String lastEventId,
      HttpServletResponse response) {
    prepare(response);
    return streamService.subscribeOrder(orderNumber, parseEventId(lastEventId));
  }

  private static Long parseEventId(String value) {
    if (value == null || value.isBlank()) {
      return null;
    }
    try {
      return Long.valueOf(value.trim());
    } catch (NumberFormatException ex) {
      return null;
    }
  }

  private static void prepare(HttpServletResponse response) {
    response.setHeader(HttpHeaders.CACHE_CONTROL, "no-cache");
    // nginx no debe acumular el stream antes de reenviarlo al navegador.
    response.setHeader("X-Accel-Buffering", "no");
  }
}
