package com.distribuidos.order.monitoring;

import com.distribuidos.order.model.OrderSagaTransition;
import com.distribuidos.order.repository.OrderSagaTransitionRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/**
 * Stream SSE de transiciones de Saga.
 *
 * <p>La fuente de verdad es la tabla persistida: un poller lee las filas nuevas del primario y las
 * reparte entre los emisores conectados, sin importar en qué instancia se escribió la transición.
 * Al reconectar, {@code Last-Event-ID} permite reproducir lo perdido; un heartbeat mantiene viva la
 * conexión a través de gateway y nginx.
 */
@Service
public class SagaEventStreamService {

  private static final Logger log = LoggerFactory.getLogger(SagaEventStreamService.class);

  private final OrderSagaTransitionRepository repository;
  private final ObjectMapper objectMapper;
  private final List<StreamClient> clients = new CopyOnWriteArrayList<>();
  private final Object lock = new Object();

  /**
   * Crea el servicio del stream.
   *
   * @param repository repositorio de transiciones.
   * @param objectMapper serializador JSON.
   */
  public SagaEventStreamService(
      OrderSagaTransitionRepository repository, ObjectMapper objectMapper) {
    this.repository = repository;
    this.objectMapper = objectMapper;
  }

  /**
   * Suscribe un cliente al stream global.
   *
   * @param lastEventId último evento recibido, o {@code null} si es una conexión nueva.
   * @return emisor SSE listo para devolverse desde el controlador.
   */
  public SseEmitter subscribeGlobal(Long lastEventId) {
    return subscribe(null, lastEventId);
  }

  /**
   * Suscribe un cliente al stream de un pedido concreto.
   *
   * @param orderNumber pedido a seguir.
   * @param lastEventId último evento recibido, o {@code null}.
   * @return emisor SSE.
   */
  public SseEmitter subscribeOrder(String orderNumber, Long lastEventId) {
    return subscribe(orderNumber, lastEventId);
  }

  private SseEmitter subscribe(String orderNumber, Long lastEventId) {
    SseEmitter emitter = newEmitter();
    StreamClient client = new StreamClient(emitter, orderNumber);
    emitter.onCompletion(() -> remove(client));
    emitter.onTimeout(() -> remove(client));
    emitter.onError(ex -> remove(client));

    synchronized (lock) {
      long latest = repository.findLatestId();
      long cursor;
      if (lastEventId != null) {
        cursor = Math.min(Math.max(lastEventId, 0), latest);
        List<OrderSagaTransition> missed =
            orderNumber == null
                ? repository.findTop200ByIdGreaterThanOrderByIdAsc(cursor)
                : repository.findTop200ByOrderNumberAndIdGreaterThanOrderByIdAsc(
                    orderNumber, cursor);
        for (OrderSagaTransition transition : missed) {
          if (!sendTransition(client, transition) || client.closed) {
            break;
          }
          cursor = transition.getId();
        }
      } else {
        cursor = latest;
        sendSnapshot(client, latest, orderNumber);
      }
      client.lastSentId = cursor;
      if (!client.closed) {
        clients.add(client);
      }
    }
    return emitter;
  }

  /** Lee transiciones nuevas y las reparte entre los clientes conectados. */
  @Scheduled(fixedDelayString = "${sdcc.monitoring.stream-poll-interval-ms:1000}")
  public void poll() {
    synchronized (lock) {
      if (clients.isEmpty()) {
        return;
      }
      long min = clients.stream().mapToLong(client -> client.lastSentId).min().orElse(-1);
      if (min < 0) {
        return;
      }
      List<OrderSagaTransition> fresh = repository.findTop200ByIdGreaterThanOrderByIdAsc(min);
      for (OrderSagaTransition transition : fresh) {
        for (StreamClient client : List.copyOf(clients)) {
          if (client.closed || transition.getId() <= client.lastSentId) {
            continue;
          }
          if (client.orderNumber == null
              || client.orderNumber.equals(transition.getOrderNumber())) {
            sendTransition(client, transition);
          }
          client.lastSentId = transition.getId();
        }
      }
    }
  }

  /** Envía un comentario SSE para que proxies y clientes no corten la conexión inactiva. */
  @Scheduled(fixedDelayString = "${sdcc.monitoring.stream-heartbeat-interval-ms:15000}")
  public void heartbeat() {
    synchronized (lock) {
      for (StreamClient client : List.copyOf(clients)) {
        try {
          client.emitter.send(SseEmitter.event().comment("ping"));
        } catch (IOException | IllegalStateException ex) {
          close(client);
        }
      }
    }
  }

  private void sendSnapshot(StreamClient client, long latest, String orderNumber) {
    Map<String, Object> payload = new LinkedHashMap<>();
    payload.put("latestEventId", latest);
    payload.put("orderNumber", orderNumber);
    payload.put("resumed", false);
    try {
      client.emitter.send(
          SseEmitter.event().name("snapshot").data(objectMapper.writeValueAsString(payload)));
    } catch (IOException | IllegalStateException ex) {
      close(client);
    }
  }

  private boolean sendTransition(StreamClient client, OrderSagaTransition transition) {
    SagaTransitionEvent event = SagaTransitionEvent.from(transition);
    try {
      client.emitter.send(
          SseEmitter.event()
              .id(String.valueOf(event.id()))
              .name("saga-transition")
              .data(objectMapper.writeValueAsString(event)));
    } catch (IOException | IllegalStateException ex) {
      close(client);
      return false;
    }
    if (client.orderNumber != null && event.terminal()) {
      try {
        client.emitter.send(
            SseEmitter.event()
                .name("end")
                .data(objectMapper.writeValueAsString(Map.of("orderNumber", event.orderNumber()))));
      } catch (IOException | IllegalStateException ex) {
        close(client);
        return true;
      }
      client.closed = true;
      clients.remove(client);
      client.emitter.complete();
    }
    return true;
  }

  /** Crea el emisor SSE; se sobrescribe en pruebas para capturar los eventos. */
  SseEmitter newEmitter() {
    return new SseEmitter(0L);
  }

  private void remove(StreamClient client) {
    client.closed = true;
    clients.remove(client);
  }

  private void close(StreamClient client) {
    client.closed = true;
    clients.remove(client);
    try {
      client.emitter.complete();
    } catch (RuntimeException ex) {
      log.debug("SSE emitter ya cerrado: {}", ex.toString());
    }
  }

  private static final class StreamClient {
    private final SseEmitter emitter;
    private final String orderNumber;
    private long lastSentId = -1;
    private boolean closed;

    private StreamClient(SseEmitter emitter, String orderNumber) {
      this.emitter = emitter;
      this.orderNumber = orderNumber;
    }
  }
}
