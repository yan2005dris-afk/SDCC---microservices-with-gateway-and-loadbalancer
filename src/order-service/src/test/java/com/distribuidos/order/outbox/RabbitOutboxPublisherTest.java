package com.distribuidos.order.outbox;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;

import com.distribuidos.order.messaging.ConfirmedRabbitSender;
import com.distribuidos.order.model.OutboxEvent;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.amqp.AmqpException;
import org.springframework.amqp.core.Message;
import org.springframework.amqp.core.MessageDeliveryMode;
import org.springframework.amqp.core.MessageProperties;
import org.springframework.amqp.rabbit.connection.CorrelationData;
import org.springframework.amqp.rabbit.core.RabbitTemplate;

class RabbitOutboxPublisherTest {

  private RabbitTemplate rabbitTemplate;
  private OutboxProperties properties;
  private RabbitOutboxPublisher publisher;

  @BeforeEach
  void setUp() {
    rabbitTemplate = mock(RabbitTemplate.class);
    properties = new OutboxProperties();
    properties.setExchange("sdcc.orders.events");
    properties.setConfirmTimeout(Duration.ofMillis(50));
    publisher =
        new RabbitOutboxPublisher(
            new ConfirmedRabbitSender(rabbitTemplate), new ObjectMapper(), properties);
  }

  @Test
  void publishesPersistentJsonEnvelopeAndAcceptsAck() throws Exception {
    doAnswer(
            invocation -> {
              CorrelationData correlationData = invocation.getArgument(3);
              correlationData.getFuture().complete(new CorrelationData.Confirm(true, null));
              return null;
            })
        .when(rabbitTemplate)
        .send(anyString(), anyString(), any(Message.class), any(CorrelationData.class));

    publisher.publish(event());

    ArgumentCaptor<Message> sent = ArgumentCaptor.forClass(Message.class);
    org.mockito.Mockito.verify(rabbitTemplate)
        .send(
            org.mockito.ArgumentMatchers.eq("sdcc.orders.events"),
            org.mockito.ArgumentMatchers.eq("order.created.v1"),
            sent.capture(),
            any(CorrelationData.class));

    Message message = sent.getValue();
    String body = new String(message.getBody(), StandardCharsets.UTF_8);
    var envelope = new ObjectMapper().readTree(body);
    assertThat(envelope.path("eventId").asText()).isEqualTo("evt-1");
    assertThat(envelope.path("eventType").asText()).isEqualTo("order.created");
    assertThat(envelope.path("eventVersion").asText()).isEqualTo("v1");
    assertThat(envelope.path("occurredAt").asText()).isNotBlank();
    assertThat(envelope.path("correlationId").asText()).isEqualTo("cid-1");
    assertThat(envelope.path("aggregateId").asText()).isEqualTo("ORD-1");
    assertThat(envelope.path("producer").asText()).isEqualTo("order-service");
    assertThat(envelope.path("payload").path("orderNumber").asText()).isEqualTo("ORD-1");

    assertThat(message.getMessageProperties().getDeliveryMode())
        .isEqualTo(MessageDeliveryMode.PERSISTENT);
    assertThat(message.getMessageProperties().getContentType())
        .isEqualTo(MessageProperties.CONTENT_TYPE_JSON);
    assertThat(message.getMessageProperties().getMessageId()).isEqualTo("evt-1");
    assertThat(message.getMessageProperties().getCorrelationId()).isEqualTo("cid-1");
    assertThat(new String(message.getBody(), StandardCharsets.UTF_8))
        .isEqualTo(envelope.toString());
    org.mockito.Mockito.verify(rabbitTemplate).setMandatory(true);
  }

  @Test
  void rejectsNegativeConfirm() {
    stubSenderFailure("RabbitMQ publisher confirm NACK");

    assertThatThrownBy(() -> publisher.publish(event()))
        .isInstanceOf(OutboxPublishException.class)
        .hasMessageContaining("NACK");
  }

  @Test
  void rejectsReturnedMessageEvenWhenBrokerAcks() {
    stubSenderFailure("RabbitMQ returned unroutable event");

    assertThatThrownBy(() -> publisher.publish(event()))
        .isInstanceOf(OutboxPublishException.class)
        .hasMessageContaining("unroutable");
  }

  @Test
  void treatsUnavailableBrokerAndConfirmTimeoutAsFailures() {
    doThrow(new AmqpException("broker unavailable"))
        .when(rabbitTemplate)
        .send(anyString(), anyString(), any(Message.class), any(CorrelationData.class));
    assertThatThrownBy(() -> publisher.publish(event())).isInstanceOf(OutboxPublishException.class);

    stubSenderFailure("RabbitMQ confirm timed out");
    assertThatThrownBy(() -> publisher.publish(event()))
        .isInstanceOf(OutboxPublishException.class)
        .hasMessageContaining("timed out");
  }

  private void stubSenderFailure(String error) {
    ConfirmedRabbitSender sender = mock(ConfirmedRabbitSender.class);
    doThrow(new IllegalStateException(error))
        .when(sender)
        .send(anyString(), anyString(), any(Message.class), any(Duration.class));
    publisher = new RabbitOutboxPublisher(sender, new ObjectMapper(), properties);
  }

  private static OutboxEvent event() {
    OutboxEvent event = new OutboxEvent();
    event.setEventId("evt-1");
    event.setEventType("order.created");
    event.setEventVersion("v1");
    event.setRoutingKey("order.created.v1");
    event.setCorrelationId("cid-1");
    event.setAggregateId("ORD-1");
    event.setPayload("{\"orderNumber\":\"ORD-1\"}");
    return event;
  }
}
