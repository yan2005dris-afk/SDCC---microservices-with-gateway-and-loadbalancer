package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.distribuidos.order.model.OrderSaga;
import com.distribuidos.order.repository.InboxProcessedEventRepository;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rabbitmq.client.Channel;
import java.nio.charset.StandardCharsets;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageProperties;

@ExtendWith(MockitoExtension.class)
class PaymentEventConsumerTest {

  private static final long DELIVERY_TAG = 7L;

  @Mock private InboxProcessedEventRepository inboxRepository;
  @Mock private OrderSagaRepository sagaRepository;
  @Mock private Channel channel;

  private PaymentEventConsumer consumer;

  @BeforeEach
  void setUp() {
    consumer = new PaymentEventConsumer(new ObjectMapper(), inboxRepository, sagaRepository);
  }

  private Message message(String body) {
    MessageProperties properties = new MessageProperties();
    properties.setDeliveryTag(DELIVERY_TAG);
    return new Message(body.getBytes(StandardCharsets.UTF_8), properties);
  }

  private String event(String eventId, String eventType, String orderNumber, String status) {
    return """
        {"eventId":"%s","eventType":"%s","eventVersion":"v1","occurredAt":"2026-12-07T20:00:00Z",
         "correlationId":"cid-1","aggregateId":"%s","producer":"payment-service",
         "payload":{"orderNumber":"%s","status":"%s"}}
        """
        .formatted(eventId, eventType, orderNumber, orderNumber, status);
  }

  @Test
  void paymentEventIsLoggedAndRecordedOnce() throws Exception {
    OrderSaga saga = new OrderSaga();
    saga.setOrderNumber("ORD-1");
    saga.setStatus(SagaStatus.COMPLETED);
    when(inboxRepository.existsByEventId("evt-1")).thenReturn(false);
    when(sagaRepository.findByOrderNumber("ORD-1")).thenReturn(Optional.of(saga));

    consumer.onMessage(
        message(event("evt-1", "order.payment.authorized.v1", "ORD-1", "AUTHORIZED")), channel);

    verify(inboxRepository).saveAndFlush(any());
    verify(channel).basicAck(DELIVERY_TAG, false);
    // No re-dirige una Saga ya terminada.
    assertThat(saga.getStatus()).isEqualTo(SagaStatus.COMPLETED);
  }

  @Test
  void duplicateEventIsAcknowledgedWithoutRecording() throws Exception {
    when(inboxRepository.existsByEventId("evt-dup")).thenReturn(true);

    consumer.onMessage(
        message(event("evt-dup", "order.payment.authorized.v1", "ORD-1", "AUTHORIZED")), channel);

    verify(inboxRepository, never()).saveAndFlush(any());
    verify(channel).basicAck(DELIVERY_TAG, false);
  }

  @Test
  void nonPaymentEventIsIgnored() throws Exception {
    consumer.onMessage(message(event("evt-x", "order.created.v1", "ORD-1", "STARTED")), channel);

    verify(inboxRepository, never()).existsByEventId(any());
    verify(channel).basicAck(DELIVERY_TAG, false);
  }

  @Test
  void failureIsDeadLetteredWithoutRequeue() throws Exception {
    when(inboxRepository.existsByEventId(any())).thenThrow(new RuntimeException("db down"));

    consumer.onMessage(
        message(event("evt-err", "order.payment.rejected.v1", "ORD-1", "REJECTED")), channel);

    verify(channel).basicNack(DELIVERY_TAG, false, false);
    verify(channel, never()).basicAck(eq(DELIVERY_TAG), any(Boolean.class));
  }

  @Test
  void recognizesPaymentEventTypes() {
    assertThat(PaymentEventConsumer.isPaymentEvent("order.payment.authorized.v1")).isTrue();
    assertThat(PaymentEventConsumer.isPaymentEvent("order.payment.rejected")).isTrue();
    assertThat(PaymentEventConsumer.isPaymentEvent("order.created.v1")).isFalse();
    assertThat(PaymentEventConsumer.isPaymentEvent(null)).isFalse();
  }
}
