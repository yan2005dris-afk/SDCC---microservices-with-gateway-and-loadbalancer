package com.distribuidos.order.monitoring;

import com.distribuidos.order.dto.OrderSagaResponse;
import com.distribuidos.order.model.Order;
import com.distribuidos.order.model.OrderSaga;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import com.distribuidos.order.repository.OrderRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.distribuidos.order.repository.OrderSagaTransitionRepository;
import com.distribuidos.order.repository.OutboxEventRepository;
import com.fasterxml.jackson.databind.JsonNode;
import java.net.URI;
import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.stream.Collectors;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.client.RestClient;

/**
 * Reconstruye el historial de un proceso a partir de su {@code correlationId}: estado actual de la
 * Saga, transiciones, eventos Outbox/Inbox con reintentos y mensajes en la DLQ.
 */
@Service
public class CorrelationHistoryService {

  private static final String DLQ_QUEUE = "orders.dlq";
  private static final String DLQ_GET_BODY =
      "{\"count\":100,\"ackmode\":\"ack_requeue_true\",\"encoding\":\"auto\",\"truncate\":50000}";

  private final OrderSagaRepository sagaRepository;
  private final OrderRepository orderRepository;
  private final OrderSagaTransitionRepository transitionRepository;
  private final OutboxEventRepository outboxRepository;
  private final InboxProcessedEventRepository inboxRepository;
  private final RestClient restClient;
  private final MonitoringProperties properties;
  private final String rabbitHost;
  private final String rabbitUser;
  private final String rabbitPassword;
  private final String rabbitVhost;

  /**
   * Crea el servicio de historial por correlación.
   *
   * @param sagaRepository repositorio de Sagas.
   * @param orderRepository repositorio de pedidos.
   * @param transitionRepository repositorio de transiciones.
   * @param outboxRepository repositorio del Outbox.
   * @param inboxRepository repositorio del Inbox.
   * @param restClient cliente HTTP acotado.
   * @param properties configuración del monitoreo.
   * @param rabbitHost host de RabbitMQ.
   * @param rabbitUser usuario de RabbitMQ.
   * @param rabbitPassword contraseña de RabbitMQ.
   * @param rabbitVhost vhost de RabbitMQ.
   */
  public CorrelationHistoryService(
      OrderSagaRepository sagaRepository,
      OrderRepository orderRepository,
      OrderSagaTransitionRepository transitionRepository,
      OutboxEventRepository outboxRepository,
      InboxProcessedEventRepository inboxRepository,
      @Qualifier("monitoringRestClient") RestClient restClient,
      MonitoringProperties properties,
      @Value("${spring.rabbitmq.host:localhost}") String rabbitHost,
      @Value("${spring.rabbitmq.username:guest}") String rabbitUser,
      @Value("${spring.rabbitmq.password:}") String rabbitPassword,
      @Value("${spring.rabbitmq.virtual-host:/}") String rabbitVhost) {
    this.sagaRepository = sagaRepository;
    this.orderRepository = orderRepository;
    this.transitionRepository = transitionRepository;
    this.outboxRepository = outboxRepository;
    this.inboxRepository = inboxRepository;
    this.restClient = restClient;
    this.properties = properties;
    this.rabbitHost = rabbitHost;
    this.rabbitUser = rabbitUser;
    this.rabbitPassword = rabbitPassword;
    this.rabbitVhost = rabbitVhost;
  }

  /**
   * Consulta el historial de una correlación.
   *
   * @param correlationId identificador de correlación.
   * @return historial consolidado; {@code found=false} si no existe nada asociado.
   */
  public CorrelationHistory find(String correlationId) {
    List<OrderSaga> sagas = sagaRepository.findByCorrelationId(correlationId);
    Set<String> orderNumbers =
        sagas.stream().map(OrderSaga::getOrderNumber).collect(Collectors.toSet());
    List<Order> orders =
        orderNumbers.isEmpty() ? List.of() : orderRepository.findByOrderNumberIn(orderNumbers);

    List<CorrelationHistory.TransitionEntry> transitions =
        transitionRepository.findByCorrelationIdOrderByIdAsc(correlationId).stream()
            .map(
                transition ->
                    new CorrelationHistory.TransitionEntry(
                        transition.getId(),
                        transition.getOrderNumber(),
                        transition.getStatus(),
                        transition.getCurrentStep(),
                        transition.getFailureReason(),
                        transition.getCreatedAt()))
            .toList();

    List<CorrelationHistory.OutboxEntry> outboxEvents =
        outboxRepository.findByCorrelationIdOrderByCreatedAtAsc(correlationId).stream()
            .map(
                event ->
                    new CorrelationHistory.OutboxEntry(
                        event.getId(),
                        event.getEventType(),
                        event.getRoutingKey(),
                        event.getStatus().name(),
                        event.getRetryCount(),
                        event.getCreatedAt(),
                        event.getPublishedAt()))
            .toList();

    List<CorrelationHistory.InboxEntry> inboxEvents =
        inboxRepository.findByCorrelationIdOrderByProcessedAtAsc(correlationId).stream()
            .map(
                event ->
                    new CorrelationHistory.InboxEntry(
                        event.getId(),
                        event.getEventType(),
                        event.getConsumerName(),
                        event.getProcessedAt()))
            .toList();

    List<String> warnings = new ArrayList<>();
    List<CorrelationHistory.DlqEntry> dlqMessages = peekDlq(correlationId, warnings);

    boolean found =
        !sagas.isEmpty()
            || !transitions.isEmpty()
            || !outboxEvents.isEmpty()
            || !inboxEvents.isEmpty()
            || !dlqMessages.isEmpty();

    return new CorrelationHistory(
        correlationId,
        found,
        sagas.stream().map(OrderSagaResponse::from).toList(),
        orders.stream()
            .map(
                order ->
                    new CorrelationHistory.OrderSummary(
                        order.getId(),
                        order.getOrderNumber(),
                        order.getCustomerName(),
                        order.getStatus(),
                        order.getTotalAmount(),
                        order.getCreatedAt()))
            .toList(),
        transitions,
        outboxEvents,
        inboxEvents,
        dlqMessages,
        warnings);
  }

  private List<CorrelationHistory.DlqEntry> peekDlq(String correlationId, List<String> warnings) {
    String vhost = URLEncoder.encode(rabbitVhost, StandardCharsets.UTF_8).replace("+", "%20");
    URI uri =
        URI.create(
            "http://"
                + rabbitHost
                + ":"
                + properties.getRabbitManagementPort()
                + "/api/queues/"
                + vhost
                + "/"
                + DLQ_QUEUE
                + "/get");
    try {
      JsonNode messages =
          restClient
              .post()
              .uri(uri)
              .headers(headers -> headers.setBasicAuth(rabbitUser, rabbitPassword))
              .contentType(MediaType.APPLICATION_JSON)
              .body(DLQ_GET_BODY)
              .retrieve()
              .body(JsonNode.class);
      List<CorrelationHistory.DlqEntry> entries = new ArrayList<>();
      if (messages != null) {
        for (JsonNode message : messages) {
          String messageCorrelation = message.path("properties").path("correlation_id").asText();
          if (!correlationId.equals(messageCorrelation)) {
            continue;
          }
          String reason = message.path("headers").path("x-last-error").asText("");
          entries.add(
              new CorrelationHistory.DlqEntry(
                  message.path("routing_key").asText(""), messageCorrelation, reason));
        }
      }
      return entries;
    } catch (RuntimeException ex) {
      warnings.add("DLQ no consultable: " + ex.getClass().getSimpleName());
      return List.of();
    }
  }
}
