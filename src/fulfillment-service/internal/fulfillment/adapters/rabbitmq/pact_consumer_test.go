package rabbitmq

import (
	"encoding/json"
	"testing"

	"github.com/pact-foundation/pact-go/v2/message/v4"
)

func TestPactConsumerPaymentAuthorized(t *testing.T) {
	ctx, consumer := newPactConsumer(t, "fulfillment-pact-payment-test")
	pact, err := v4.NewAsynchronousPact(v4.Config{
		Consumer: "fulfillment-service",
		Provider: "payment-service",
		PactDir:  pactDirectory(t),
	})
	if err != nil {
		t.Fatal(err)
	}
	message := map[string]any{
		"eventId":       "550e8400-e29b-41d4-a716-446655440010",
		"eventType":     "order.payment.authorized",
		"eventVersion":  "v1",
		"occurredAt":    "2026-12-07T20:00:00Z",
		"correlationId": "cid-12345",
		"aggregateId":   "ORD-PACT-PAYMENT",
		"producer":      "payment-service",
		"payload": map[string]any{
			"orderNumber": "ORD-PACT-PAYMENT",
			"paymentId":   "pay-9f8e7d6c",
			"status":      "AUTHORIZED",
			"amount":      3799.98,
		},
	}
	pact.AddAsynchronousMessage().
		ExpectsToReceive("an order payment authorized event").
		WithMetadata(map[string]string{"contentType": "application/json"}).
		WithJSONContent(message).
		ConsumedBy(func(message v4.AsynchronousMessage) error {
			return consumer.Handle(ctx, message.Contents)
		}).Verify(t)
}

func TestPactConsumerFulfillmentRequested(t *testing.T) {
	ctx, consumer := newPactConsumer(t, "fulfillment-pact-order-test")
	pact, err := v4.NewAsynchronousPact(v4.Config{
		Consumer: "fulfillment-service",
		Provider: "order-service",
		PactDir:  pactDirectory(t),
	})
	if err != nil {
		t.Fatal(err)
	}
	message := map[string]any{
		"eventId":       "550e8400-e29b-41d4-a716-446655440011",
		"eventType":     "order.fulfillment.requested",
		"eventVersion":  "v1",
		"occurredAt":    "2026-12-07T20:00:00Z",
		"correlationId": "cid-12345",
		"aggregateId":   "ORD-PACT-REQUEST",
		"producer":      "order-service",
		"payload": map[string]any{
			"orderNumber": "ORD-PACT-REQUEST",
			"status":      "FULFILLMENT_PENDING",
		},
	}
	pact.AddAsynchronousMessage().
		ExpectsToReceive("an order fulfillment requested event").
		WithMetadata(map[string]string{"contentType": "application/json"}).
		WithJSONContent(message).
		ConsumedBy(func(message v4.AsynchronousMessage) error {
			return consumer.Handle(ctx, message.Contents)
		}).Verify(t)
}

func TestPactConsumerOrderServiceFulfillmentResults(t *testing.T) {
	pact, err := v4.NewAsynchronousPact(v4.Config{
		Consumer: "order-service",
		Provider: "fulfillment-service",
		PactDir:  pactDirectory(t),
	})
	if err != nil {
		t.Fatal(err)
	}
	for _, status := range []string{"READY", "FAILED"} {
		status := status
		eventType := "completed"
		if status == "FAILED" {
			eventType = "failed"
		}
		pact.AddAsynchronousMessage().
			ExpectsToReceive("order.fulfillment." + eventType + ".v1").
			WithMetadata(map[string]string{"contentType": "application/json"}).
			WithJSONContent(contractFulfillment(status)).
			ConsumedBy(func(message v4.AsynchronousMessage) error {
				var envelope Envelope
				if err := json.Unmarshal(message.Contents, &envelope); err != nil {
					return err
				}
				if envelope.EventType != "order.fulfillment."+eventType {
					t.Errorf("eventType = %q, want %q", envelope.EventType, "order.fulfillment."+eventType)
				}
				return nil
			}).Verify(t)
	}
}
