package com.distribuidos.order.it;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.distribuidos.order.loadbalancer.InventoryStockClient;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.distribuidos.order.repository.OutboxEventRepository;
import com.distribuidos.order.saga.IdempotentInboxService;
import com.distribuidos.order.saga.OutboxMessage;
import com.distribuidos.order.saga.SagaPersistenceService;
import com.distribuidos.order.saga.SagaStatus;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.testcontainers.containers.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

/**
 * Prueba de integración con PostgreSQL real para validar:
 *
 * <ul>
 *   <li>Atomicidad entre {@code order_sagas} y {@code outbox_events} en una única transacción.
 *   <li>Restricción única de {@code event_id} en {@code inbox_processed_events}.
 * </ul>
 */
@Testcontainers
@SpringBootTest(
    webEnvironment = SpringBootTest.WebEnvironment.NONE,
    properties = {
      "eureka.client.enabled=false",
      "spring.jpa.hibernate.ddl-auto=none",
      "sdcc.datasource.health.interval=60s",
      "sdcc.shutdown.drain-delay=0s"
    })
class SagaOutboxInboxIT {

  @Container
  static final PostgreSQLContainer<?> POSTGRES =
      new PostgreSQLContainer<>("postgres:17-alpine")
          .withDatabaseName("orders_db")
          .withInitScript("it/orders-schema.sql");

  @DynamicPropertySource
  static void configure(DynamicPropertyRegistry registry) {
    registry.add("sdcc.datasource.username", POSTGRES::getUsername);
    registry.add("sdcc.datasource.password", POSTGRES::getPassword);
    registry.add("sdcc.datasource.primary.url", POSTGRES::getJdbcUrl);
    registry.add("sdcc.datasource.replicas[0].name", () -> "REPLICA_1");
    registry.add("sdcc.datasource.replicas[0].url", POSTGRES::getJdbcUrl);
  }

  @MockitoBean private InventoryStockClient inventoryStockClient;

  @Autowired private SagaPersistenceService sagaPersistenceService;
  @Autowired private IdempotentInboxService idempotentInboxService;
  @Autowired private OrderSagaRepository sagaRepository;
  @Autowired private OutboxEventRepository outboxRepository;
  @Autowired private InboxProcessedEventRepository inboxRepository;

  @Test
  void sagaTransitionAndOutboxCommitOrRollbackTogether() {
    String orderNumber = "ORD-TX-ROLLBACK-1";
    OutboxMessage msg =
        new OutboxMessage(
            "order.created", "order.created.v1", "{\"orderNumber\":\"ORD-TX-ROLLBACK-1\"}");

    assertThatThrownBy(
            () ->
                sagaPersistenceService.recordTransitionWithHook(
                    orderNumber,
                    SagaStatus.STARTED,
                    "CREATE_ORDER",
                    "cid-rollback",
                    null,
                    msg,
                    () -> {
                      throw new IllegalStateException("simulated failure");
                    }))
        .isInstanceOf(IllegalStateException.class);

    assertThat(sagaRepository.findByOrderNumber(orderNumber)).isEmpty();
    assertThat(outboxRepository.findByAggregateIdOrderByCreatedAtAsc(orderNumber)).isEmpty();

    sagaPersistenceService.recordTransition(
        orderNumber, SagaStatus.STARTED, "CREATE_ORDER", "cid-ok", null, msg);

    assertThat(sagaRepository.findByOrderNumber(orderNumber)).isPresent();
    assertThat(outboxRepository.findByAggregateIdOrderByCreatedAtAsc(orderNumber)).hasSize(1);
  }

  @Test
  void inboxUniqueConstraintPreventsDuplicateEventProcessing() {
    AtomicInteger count = new AtomicInteger();
    boolean first =
        idempotentInboxService.processIdempotently(
            "evt-unique-1",
            "order.payment.authorized",
            "order-service",
            "cid-1",
            count::incrementAndGet);
    boolean second =
        idempotentInboxService.processIdempotently(
            "evt-unique-1",
            "order.payment.authorized",
            "order-service",
            "cid-1",
            count::incrementAndGet);

    assertThat(first).isTrue();
    assertThat(second).isFalse();
    assertThat(count.get()).isEqualTo(1);
    assertThat(inboxRepository.existsByEventId("evt-unique-1")).isTrue();
  }
}
