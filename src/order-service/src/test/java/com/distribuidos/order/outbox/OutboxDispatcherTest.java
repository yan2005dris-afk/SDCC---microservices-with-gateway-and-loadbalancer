package com.distribuidos.order.outbox;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doNothing;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.distribuidos.order.datasource.RoutingContextHolder;
import com.distribuidos.order.model.OutboxEvent;
import com.distribuidos.order.model.OutboxStatus;
import com.distribuidos.order.repository.OutboxEventRepository;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.Pageable;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.SimpleTransactionStatus;

class OutboxDispatcherTest {

  private OutboxEventRepository repository;
  private OutboxPublisher publisher;
  private OutboxProperties properties;
  private OutboxEvent event;
  private OutboxDispatcher dispatcher;

  @BeforeEach
  void setUp() {
    repository = mock(OutboxEventRepository.class);
    publisher = mock(OutboxPublisher.class);
    properties = new OutboxProperties();
    properties.setBatchSize(10);
    properties.setConfirmTimeout(Duration.ofMillis(50));
    PlatformTransactionManager transactionManager = mock(PlatformTransactionManager.class);
    when(transactionManager.getTransaction(any())).thenReturn(new SimpleTransactionStatus());
    event = new OutboxEvent();
    event.setEventId("evt-1");
    event.setEventType("order.created");
    event.setEventVersion("v1");
    event.setRoutingKey("order.created.v1");
    event.setCorrelationId("cid-1");
    event.setAggregateId("ORD-1");
    event.setPayload("{\"orderNumber\":\"ORD-1\"}");
    when(repository.findByStatusForUpdateOrderByCreatedAtAscIdAsc(
            eq(OutboxStatus.PENDING), any(Pageable.class)))
        .thenReturn(List.of(event));
    dispatcher = new OutboxDispatcher(repository, publisher, properties, transactionManager);
  }

  @AfterEach
  void clearRoutingContext() {
    RoutingContextHolder.clear();
  }

  @Test
  void marksEventPublishedOnlyAfterSuccessfulConfirm() {
    doNothing().when(publisher).publish(event);

    dispatcher.dispatchPendingEvents();

    assertThat(event.getStatus()).isEqualTo(OutboxStatus.PUBLISHED);
    assertThat(event.getPublishedAt()).isNotNull();
    assertThat(event.getRetryCount()).isZero();
    assertThat(RoutingContextHolder.get()).isNull();
    verify(repository)
        .findByStatusForUpdateOrderByCreatedAtAscIdAsc(
            eq(OutboxStatus.PENDING), any(Pageable.class));
  }

  @ParameterizedTest
  @ValueSource(strings = {"broker unavailable", "NACK", "timed out"})
  void failedPublishingKeepsEventPendingAndIncrementsRetryCount(String failure) {
    doThrow(new OutboxPublishException(failure)).when(publisher).publish(event);

    dispatcher.dispatchPendingEvents();

    assertThat(event.getStatus()).isEqualTo(OutboxStatus.PENDING);
    assertThat(event.getPublishedAt()).isNull();
    assertThat(event.getRetryCount()).isEqualTo(1);
    assertThat(RoutingContextHolder.get()).isNull();
  }

  @Test
  void retryAfterBrokerRecoveryReusesTheSameEventId() {
    doThrow(new OutboxPublishException("broker unavailable"))
        .doNothing()
        .when(publisher)
        .publish(event);

    dispatcher.dispatchPendingEvents();
    dispatcher.dispatchPendingEvents();

    ArgumentCaptor<OutboxEvent> publishedEvents = ArgumentCaptor.forClass(OutboxEvent.class);
    verify(publisher, org.mockito.Mockito.times(2)).publish(publishedEvents.capture());
    assertThat(publishedEvents.getAllValues())
        .extracting(OutboxEvent::getEventId)
        .containsExactly("evt-1", "evt-1");
    assertThat(event.getStatus()).isEqualTo(OutboxStatus.PUBLISHED);
    assertThat(event.getRetryCount()).isEqualTo(1);
  }
}
