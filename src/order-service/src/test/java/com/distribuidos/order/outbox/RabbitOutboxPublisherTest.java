package com.distribuidos.order.outbox;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;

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
import org.springframework.amqp.core.MessagePostProcessor;
import org.springframework.amqp.core.MessageProperties;
import org.springframework.amqp.core.ReturnedMessage;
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
    publisher = new RabbitOutboxPublisher(rabbitTemplate, new ObjectMapper(), properties);
  }

  @Test
  void publishesPersistentJsonEnvelopeAndAcceptsAck() throws Exception {
    doAnswer(
            invocation -> {
              CorrelationData correlationData = invocation.getArgument(4);
              correlationData.getFuture().complete(new CorrelationData.Confirm(true, null));
              return null;
            })
        .when(rabbitTemplate)
        .convertAndSend(
            anyString(),
            anyString(),
            any(),
            any(MessagePostProcessor.class),
            any(CorrelationData.class));

    publisher.publish(event());

    ArgumentCaptor<String> body = ArgumentCaptor.forClass(String.class);
    ArgumentCaptor<MessagePostProcessor> processor =
        ArgumentCaptor.forClass(MessagePostProcessor.class);
    org.mockito.Mockito.verify(rabbitTemplate)
        .convertAndSend(
            org.mockito.ArgumentMatchers.eq("sdcc.orders.events"),
            org.mockito.ArgumentMatchers.eq("order.created.v1"),
            body.capture(),
            processor.capture(),
            any(CorrelationData.class));

    var envelope = new ObjectMapper().readTree(body.getValue());
    assertThat(envelope.path("eventId").asText()).isEqualTo("evt-1");
    assertThat(envelope.path("eventType").asText()).isEqualTo("order.created");
    assertThat(envelope.path("eventVersion").asText()).isEqualTo("v1");
    assertThat(envelope.path("occurredAt").asText()).isNotBlank();
    assertThat(envelope.path("correlationId").asText()).isEqualTo("cid-1");
    assertThat(envelope.path("aggregateId").asText()).isEqualTo("ORD-1");
    assertThat(envelope.path("producer").asText()).isEqualTo("order-service");
    assertThat(envelope.path("payload").path("orderNumber").asText()).isEqualTo("ORD-1");

    Message message =
        processor
            .getValue()
            .postProcessMessage(
                new Message(
                    body.getValue().getBytes(StandardCharsets.UTF_8), new MessageProperties()));
    assertThat(message.getMessageProperties().getDeliveryMode())
        .isEqualTo(MessageDeliveryMode.PERSISTENT);
    assertThat(message.getMessageProperties().getContentType())
        .isEqualTo(MessageProperties.CONTENT_TYPE_JSON);
    assertThat(message.getMessageProperties().getMessageId()).isEqualTo("evt-1");
    assertThat(message.getMessageProperties().getCorrelationId()).isEqualTo("cid-1");
    assertThat(new String(message.getBody(), StandardCharsets.UTF_8)).isEqualTo(body.getValue());
    org.mockito.Mockito.verify(rabbitTemplate).setMandatory(true);
  }

  @Test
  void rejectsNegativeConfirm() {
    doAnswer(
            invocation -> {
              CorrelationData correlationData = invocation.getArgument(4);
              correlationData.getFuture().complete(new CorrelationData.Confirm(false, "rejected"));
              return null;
            })
        .when(rabbitTemplate)
        .convertAndSend(
            anyString(),
            anyString(),
            any(),
            any(MessagePostProcessor.class),
            any(CorrelationData.class));

    assertThatThrownBy(() -> publisher.publish(event()))
        .isInstanceOf(OutboxPublishException.class)
        .hasMessageContaining("NACK");
  }

  @Test
  void rejectsReturnedMessageEvenWhenBrokerAcks() {
    doAnswer(
            invocation -> {
              CorrelationData correlationData = invocation.getArgument(4);
              correlationData.setReturned(
                  new ReturnedMessage(
                      new Message(new byte[0], new MessageProperties()),
                      312,
                      "NO_ROUTE",
                      "sdcc.orders.events",
                      "order.created.v1"));
              correlationData.getFuture().complete(new CorrelationData.Confirm(true, null));
              return null;
            })
        .when(rabbitTemplate)
        .convertAndSend(
            anyString(),
            anyString(),
            any(),
            any(MessagePostProcessor.class),
            any(CorrelationData.class));

    assertThatThrownBy(() -> publisher.publish(event()))
        .isInstanceOf(OutboxPublishException.class)
        .hasMessageContaining("unroutable");
  }

  @Test
  void treatsUnavailableBrokerAndConfirmTimeoutAsFailures() {
    doThrow(new AmqpException("broker unavailable"))
        .when(rabbitTemplate)
        .convertAndSend(
            anyString(),
            anyString(),
            any(),
            any(MessagePostProcessor.class),
            any(CorrelationData.class));
    assertThatThrownBy(() -> publisher.publish(event())).isInstanceOf(OutboxPublishException.class);

    org.mockito.Mockito.reset(rabbitTemplate);
    properties.setConfirmTimeout(Duration.ofMillis(1));
    publisher = new RabbitOutboxPublisher(rabbitTemplate, new ObjectMapper(), properties);
    org.mockito.Mockito.doNothing()
        .when(rabbitTemplate)
        .convertAndSend(
            anyString(),
            anyString(),
            any(),
            any(MessagePostProcessor.class),
            any(CorrelationData.class));
    assertThatThrownBy(() -> publisher.publish(event()))
        .isInstanceOf(OutboxPublishException.class)
        .hasMessageContaining("timed out");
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
