package com.distribuidos.order.monitoring;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.distribuidos.order.model.OrderSagaTransition;
import com.distribuidos.order.repository.OrderSagaTransitionRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.OffsetDateTime;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.web.servlet.mvc.method.annotation.ResponseBodyEmitter;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/** Pruebas del stream SSE: snapshot inicial, replay por Last-Event-ID, fanout y cierre terminal. */
class SagaEventStreamServiceTest {

  private OrderSagaTransitionRepository repository;
  private final List<String> events = new ArrayList<>();
  private final List<RecordingEmitter> emitters = new ArrayList<>();
  private SagaEventStreamService service;

  @BeforeEach
  void setUp() {
    repository = mock(OrderSagaTransitionRepository.class);
    service =
        new SagaEventStreamService(repository, new ObjectMapper().findAndRegisterModules()) {
          @Override
          SseEmitter newEmitter() {
            RecordingEmitter emitter = new RecordingEmitter(events);
            emitters.add(emitter);
            return emitter;
          }
        };
  }

  @Test
  void freshConnectionReceivesSnapshot() {
    when(repository.findLatestId()).thenReturn(7L);

    service.subscribeGlobal(null);

    assertThat(events).anyMatch(event -> event.contains("\"latestEventId\":7"));
  }

  @Test
  void reconnectReplaysMissedTransitions() {
    when(repository.findLatestId()).thenReturn(9L);
    when(repository.findTop200ByIdGreaterThanOrderByIdAsc(4L))
        .thenReturn(
            List.of(
                transition(5L, "ORD-1", "STARTED"), transition(6L, "ORD-1", "PAYMENT_PENDING")));

    service.subscribeGlobal(4L);

    assertThat(events).anyMatch(event -> event.contains("\"id\":5"));
    assertThat(events).anyMatch(event -> event.contains("\"id\":6"));
  }

  @Test
  void orderStreamEndsOnTerminalTransition() {
    when(repository.findLatestId()).thenReturn(0L);
    when(repository.findTop200ByOrderNumberAndIdGreaterThanOrderByIdAsc("ORD-1", 0L))
        .thenReturn(List.of(transition(8L, "ORD-1", "COMPLETED")));

    service.subscribeOrder("ORD-1", 0L);

    assertThat(emitters.get(0).completed).isTrue();
    assertThat(events).anyMatch(event -> event.contains("\"status\":\"COMPLETED\""));
    assertThat(events).contains("{\"orderNumber\":\"ORD-1\"}");
  }

  @Test
  void pollFansOutNewTransitionsToConnectedClients() {
    when(repository.findLatestId()).thenReturn(0L);
    service.subscribeGlobal(null);

    when(repository.findTop200ByIdGreaterThanOrderByIdAsc(0L))
        .thenReturn(List.of(transition(3L, "ORD-2", "INVENTORY_RESERVED")));
    service.poll();

    assertThat(events).anyMatch(event -> event.contains("ORD-2"));
  }

  @Test
  void orderFilterIgnoresOtherOrders() {
    when(repository.findLatestId()).thenReturn(0L);
    service.subscribeOrder("ORD-1", null);

    when(repository.findTop200ByIdGreaterThanOrderByIdAsc(0L))
        .thenReturn(List.of(transition(4L, "ORD-2", "STARTED")));
    service.poll();

    assertThat(events).noneMatch(event -> event.contains("ORD-2"));
  }

  private static OrderSagaTransition transition(long id, String orderNumber, String status) {
    OrderSagaTransition transition = new OrderSagaTransition();
    ReflectionTestUtils.setField(transition, "id", id);
    transition.setOrderNumber(orderNumber);
    transition.setCorrelationId("cid-" + id);
    transition.setStatus(status);
    transition.setCurrentStep("STEP");
    transition.setCreatedAt(OffsetDateTime.parse("2026-12-09T12:00:00Z"));
    return transition;
  }

  private static final class RecordingEmitter extends SseEmitter {
    private final List<String> events;
    private boolean completed;

    private RecordingEmitter(List<String> events) {
      super(0L);
      this.events = events;
    }

    @Override
    public void send(SseEventBuilder builder) {
      for (ResponseBodyEmitter.DataWithMediaType data : builder.build()) {
        events.add(String.valueOf(data.getData()));
      }
    }

    @Override
    public void complete() {
      completed = true;
    }
  }
}
