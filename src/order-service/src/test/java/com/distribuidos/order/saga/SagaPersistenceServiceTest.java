package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.distribuidos.order.datasource.RoutedReadExecutor;
import com.distribuidos.order.dto.OrderSagaResponse;
import com.distribuidos.order.model.InboxProcessedEvent;
import com.distribuidos.order.model.OrderSaga;
import com.distribuidos.order.model.OrderSagaTransition;
import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.distribuidos.order.repository.OrderSagaTransitionRepository;
import com.distribuidos.order.repository.OutboxEventRepository;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicInteger;
import org.junit.jupiter.api.Test;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionStatus;
import org.springframework.transaction.support.SimpleTransactionStatus;

/** Pruebas unitarias de persistencia transaccional de Saga/Outbox e Inbox idempotente. */
class SagaPersistenceServiceTest {

  @Test
  void recordTransitionPersistsSagaAndOutboxEvent() {
    OrderSagaRepository sagaRepo = mock(OrderSagaRepository.class);
    OutboxEventRepository outboxRepo = mock(OutboxEventRepository.class);
    OrderSagaTransitionRepository transitionRepo = mock(OrderSagaTransitionRepository.class);
    RoutedReadExecutor readExecutor = mock(RoutedReadExecutor.class);
    PlatformTransactionManager txManager = mock(PlatformTransactionManager.class);
    when(txManager.getTransaction(any())).thenReturn(new SimpleTransactionStatus());
    when(sagaRepo.findByOrderNumber("ORD-1")).thenReturn(Optional.empty());
    when(sagaRepo.saveAndFlush(any(OrderSaga.class))).thenAnswer(inv -> inv.getArgument(0));
    when(outboxRepo.saveAndFlush(any(OutboxEvent.class))).thenAnswer(inv -> inv.getArgument(0));
    when(transitionRepo.saveAndFlush(any(OrderSagaTransition.class)))
        .thenAnswer(inv -> inv.getArgument(0));

    SagaPersistenceService service =
        new SagaPersistenceService(sagaRepo, outboxRepo, transitionRepo, readExecutor, txManager);

    OrderSagaResponse result =
        service.recordTransition(
            "ORD-1",
            SagaStatus.STARTED,
            "CREATE_ORDER",
            "cid-1",
            null,
            new OutboxMessage("order.created", "order.created.v1", "{\"orderNumber\":\"ORD-1\"}"));

    assertThat(result.orderNumber()).isEqualTo("ORD-1");
    assertThat(result.status()).isEqualTo("STARTED");
    assertThat(result.terminal()).isFalse();
    verify(sagaRepo).saveAndFlush(any(OrderSaga.class));
    verify(transitionRepo).saveAndFlush(any(OrderSagaTransition.class));
    verify(outboxRepo).saveAndFlush(any(OutboxEvent.class));
    verify(txManager).commit(any(TransactionStatus.class));
  }

  @Test
  void idempotentInboxSkipsDuplicateEventId() {
    InboxProcessedEventRepository inboxRepo = mock(InboxProcessedEventRepository.class);
    PlatformTransactionManager txManager = mock(PlatformTransactionManager.class);
    when(txManager.getTransaction(any())).thenReturn(new SimpleTransactionStatus());

    IdempotentInboxService inboxService = new IdempotentInboxService(inboxRepo, txManager);

    AtomicInteger executions = new AtomicInteger();
    when(inboxRepo.existsByEventId("evt-1")).thenReturn(false).thenReturn(true);
    when(inboxRepo.saveAndFlush(any(InboxProcessedEvent.class)))
        .thenAnswer(inv -> inv.getArgument(0));

    boolean first =
        inboxService.processIdempotently(
            "evt-1",
            "order.payment.authorized",
            "order-service",
            "cid-1",
            executions::incrementAndGet);
    boolean second =
        inboxService.processIdempotently(
            "evt-1",
            "order.payment.authorized",
            "order-service",
            "cid-1",
            executions::incrementAndGet);

    assertThat(first).isTrue();
    assertThat(second).isFalse();
    assertThat(executions.get()).isEqualTo(1);
  }

  @Test
  void idempotentInboxHandlesConcurrentUniqueConstraintViolation() {
    InboxProcessedEventRepository inboxRepo = mock(InboxProcessedEventRepository.class);
    PlatformTransactionManager txManager = mock(PlatformTransactionManager.class);
    when(txManager.getTransaction(any())).thenReturn(new SimpleTransactionStatus());
    // First check (inside the tx) misses; the re-check after the unique violation
    // sees the winner's committed row. The constraint name is deliberately a
    // Hibernate-style generated one: duplicate detection must not depend on it.
    when(inboxRepo.existsByEventId("evt-race")).thenReturn(false, true);
    when(inboxRepo.saveAndFlush(any(InboxProcessedEvent.class)))
        .thenThrow(
            new DataIntegrityViolationException(
                "duplicate key value violates unique constraint",
                new org.hibernate.exception.ConstraintViolationException(
                    "duplicate event ID",
                    new java.sql.SQLException("duplicate", "23505"),
                    "UKx7f9processedEventId")));

    IdempotentInboxService inboxService = new IdempotentInboxService(inboxRepo, txManager);
    Runnable action = mock(Runnable.class);

    boolean processed =
        inboxService.processIdempotently(
            "evt-race", "order.payment.authorized", "order-service", "cid-2", action);

    assertThat(processed).isFalse();
    verify(action, never()).run();
  }
}
