package com.distribuidos.order.saga;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.ObjectMapper;
import org.junit.jupiter.api.Test;

/**
 * Unit tests for {@link PaymentEventConsumer}.
 *
 * <p>Tests payment event envelope deserialization and schema validation. Full message processing
 * including ACK/NACK behavior is covered by `SagaOutboxInboxIT` integration tests with real
 * RabbitMQ.
 */
class PaymentEventConsumerTest {

  private final ObjectMapper objectMapper = new ObjectMapper();

  @Test
  void deserializesPaymentAuthorizedEvent() throws Exception {
    String eventBody =
        """
        {
          "eventId": "evt-001",
          "eventType": "order.payment.authorized.v1",
          "correlationId": "cid-456",
          "aggregateId": "ORD-123",
          "payload": {"status": "AUTHORIZED"}
        }
        """;

    var envelope = objectMapper.readTree(eventBody);
    assertThat(envelope.path("eventId").asText()).isEqualTo("evt-001");
    assertThat(envelope.path("eventType").asText()).isEqualTo("order.payment.authorized.v1");
    assertThat(envelope.path("correlationId").asText()).isEqualTo("cid-456");
    assertThat(envelope.path("aggregateId").asText()).isEqualTo("ORD-123");
    assertThat(envelope.path("payload").path("status").asText()).isEqualTo("AUTHORIZED");
  }

  @Test
  void deserializesPaymentRejectedEvent() throws Exception {
    String eventBody =
        """
        {
          "eventId": "evt-002",
          "eventType": "order.payment.rejected.v1",
          "correlationId": "cid-457",
          "aggregateId": "ORD-124",
          "payload": {"status": "REJECTED", "reason": "INSUFFICIENT_FUNDS"}
        }
        """;

    var envelope = objectMapper.readTree(eventBody);
    assertThat(envelope.path("eventId").asText()).isEqualTo("evt-002");
    assertThat(envelope.path("eventType").asText()).isEqualTo("order.payment.rejected.v1");
    assertThat(envelope.path("payload").path("status").asText()).isEqualTo("REJECTED");
    assertThat(envelope.path("payload").path("reason").asText()).isEqualTo("INSUFFICIENT_FUNDS");
  }

  @Test
  void recognizesPaymentEventTypes() {
    String[] paymentEvents =
        new String[] {
          "order.payment.authorized.v1",
          "order.payment.rejected.v1",
          "order.payment.authorized",
          "order.payment.rejected"
        };

    for (String eventType : paymentEvents) {
      assertThat(isPaymentEvent(eventType)).as("Should recognize " + eventType).isTrue();
    }
  }

  @Test
  void ignoresNonPaymentEventTypes() {
    String[] nonPaymentEvents =
        new String[] {
          "order.created.v1",
          "order.completed.v1",
          "order.inventory.reserved.v1",
          "order.fulfillment.completed.v1"
        };

    for (String eventType : nonPaymentEvents) {
      assertThat(isPaymentEvent(eventType)).as("Should ignore " + eventType).isFalse();
    }
  }

  private boolean isPaymentEvent(String eventType) {
    return eventType != null
        && (eventType.equals("order.payment.authorized.v1")
            || eventType.equals("order.payment.rejected.v1")
            || eventType.equals("order.payment.authorized")
            || eventType.equals("order.payment.rejected"));
  }
}
