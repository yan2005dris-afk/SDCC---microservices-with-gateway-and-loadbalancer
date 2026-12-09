package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.distribuidos.order.messaging.ConsumerFailureClassifier;
import com.distribuidos.order.messaging.ConsumerFailureHandler;
import com.distribuidos.order.messaging.RetryProperties;
import com.distribuidos.order.messaging.RetryRepublisher;
import com.distribuidos.order.model.OrderSaga;
import com.distribuidos.order.repository.OrderSagaRepository;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.rabbitmq.client.Channel;
import java.nio.charset.StandardCharsets;
import java.time.OffsetDateTime;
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

  @Mock private IdempotentInboxService inbox;
  @Mock private ConsumerFailureHandler failureHandler;
  @Mock private RetryRepublisher republisher;
  @Mock private OrderSagaRepository sagaRepository;
  @Mock private Channel channel;

  private PaymentEventConsumer consumer;

  @BeforeEach
  void setUp() {
    consumer = new PaymentEventConsumer(new ObjectMapper(), inbox, sagaRepository, failureHandler);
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
  void firstDelivery_persistsInboxWithMetadata_thenAcks() throws Exception {
    OrderSaga saga = new OrderSaga();
    saga.setOrderNumber("ORD-1");
    saga.setStatus(SagaStatus.COMPLETED);
    InboxEventMetadata metadata =
        new InboxEventMetadata(
            "evt-1",
            "order.payment.authorized.v1",
            "PaymentEventConsumer",
            "cid-1",
            OffsetDateTime.parse("2026-12-07T20:00:00Z"),
            "ORD-1");
    when(inbox.processIdempotently(eq(metadata), any()))
        .thenAnswer(
            invocation -> {
              invocation.<Runnable>getArgument(1).run();
              return true;
            });
    when(sagaRepository.findByOrderNumber("ORD-1")).thenReturn(Optional.of(saga));

    consumer.onMessage(
        message(event("evt-1", "order.payment.authorized.v1", "ORD-1", "AUTHORIZED")), channel);

    var order = inOrder(inbox, channel);
    order.verify(inbox).processIdempotently(eq(metadata), any());
    order.verify(channel).basicAck(DELIVERY_TAG, false);
    // No re-dirige una Saga ya terminada.
    assertThat(saga.getStatus()).isEqualTo(SagaStatus.COMPLETED);
  }

  @Test
  void duplicateEventId_acksWithoutSecondEffect() throws Exception {
    when(inbox.processIdempotently(any(), any())).thenReturn(false);

    consumer.onMessage(
        message(event("evt-dup", "order.payment.authorized.v1", "ORD-1", "AUTHORIZED")), channel);

    verifyNoInteractions(sagaRepository);
    verify(channel).basicAck(DELIVERY_TAG, false);
  }

  @Test
  void nonPaymentEvent_acksWithoutInbox() throws Exception {
    consumer.onMessage(message(event("evt-x", "order.created.v1", "ORD-1", "STARTED")), channel);

    verifyNoInteractions(inbox);
    verify(channel).basicAck(DELIVERY_TAG, false);
  }

  @Test
  void inboxThrowsTransient_delegatesToFailureHandler_noAck() throws Exception {
    RuntimeException error = new RuntimeException("db down");
    when(inbox.processIdempotently(any(), any())).thenThrow(error);
    Message delivery = message(event("evt-err", "order.payment.rejected.v1", "ORD-1", "REJECTED"));

    consumer.onMessage(delivery, channel);

    verify(failureHandler)
        .handle(delivery, channel, PaymentEventConsumer.QUEUE, error, "evt-err", "cid-1");
    verify(channel, never()).basicAck(eq(DELIVERY_TAG), any(Boolean.class));
  }

  @Test
  void missingEventId_isPermanent_deadLettered() throws Exception {
    ConsumerFailureHandler realHandler =
        new ConsumerFailureHandler(
            new ConsumerFailureClassifier(), republisher, new RetryProperties());
    PaymentEventConsumer listener =
        new PaymentEventConsumer(new ObjectMapper(), inbox, sagaRepository, realHandler);
    Message delivery = message(event("", "order.payment.rejected.v1", "ORD-1", "REJECTED"));

    listener.onMessage(delivery, channel);

    verifyNoInteractions(inbox, republisher);
    verify(channel).basicNack(DELIVERY_TAG, false, false);
    verify(channel, never()).basicAck(eq(DELIVERY_TAG), any(Boolean.class));
  }

  @Test
  void foreignProducerEvent_acksWithoutInbox() throws Exception {
    // order-service también publica order.payment.authorized.v1 desde su Outbox.
    String body =
        event("evt-order", "order.payment.authorized.v1", "ORD-1", "AUTHORIZED")
            .replace("\"producer\":\"payment-service\"", "\"producer\":\"order-service\"");

    consumer.onMessage(message(body), channel);

    verifyNoInteractions(inbox);
    verify(channel).basicAck(DELIVERY_TAG, false);
  }

  @Test
  void recognizesPaymentEventTypes() {
    assertThat(PaymentEventConsumer.isPaymentEvent("order.payment.authorized.v1")).isTrue();
    assertThat(PaymentEventConsumer.isPaymentEvent("order.payment.rejected")).isTrue();
    assertThat(PaymentEventConsumer.isPaymentEvent("order.created.v1")).isFalse();
    assertThat(PaymentEventConsumer.isPaymentEvent(null)).isFalse();
  }
}
