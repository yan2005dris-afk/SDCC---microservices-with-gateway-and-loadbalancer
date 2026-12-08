package rabbitmq

import (
	"context"
	"encoding/json"
	"errors"
	"testing"
	"time"

	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/postgres"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

type recordingPublisher struct {
	fulfillments []domain.Fulfillment
}

func (p *recordingPublisher) Publish(_ context.Context, event domain.OutboxEvent) error {
	p.fulfillments = append(p.fulfillments, event.Fulfillment)
	return nil
}

func TestConsumerPersistsInboxAndPreparesRequestedOrderIdempotently(t *testing.T) {
	ctx := context.Background()
	db, repo, err := postgres.OpenSQLite(ctx, "file:fulfillment-consumer-test?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	publisher := &recordingPublisher{}
	service := app.NewService(repo, publisher)
	consumer := &Consumer{service: service}

	requested := testEvent("550e8400-e29b-41d4-a716-446655440012", "order.fulfillment.requested", "order-service", map[string]any{
		"orderNumber": "ORD-EVENT",
		"items":       []map[string]any{{"productCode": "SKU-1", "productName": "Item", "quantity": 2}},
	})
	body, err := json.Marshal(requested)
	if err != nil {
		t.Fatal(err)
	}
	if err := consumer.Handle(ctx, body); err != nil {
		t.Fatal(err)
	}
	if err := consumer.Handle(ctx, body); err != nil {
		t.Fatal(err)
	}
	if len(publisher.fulfillments) != 1 {
		t.Fatalf("publisher called %d times for duplicate request, want once", len(publisher.fulfillments))
	}
	fulfillment, found, err := repo.Get(ctx, "ORD-EVENT")
	if err != nil {
		t.Fatal(err)
	}
	if !found || fulfillment.Status != "READY" || fulfillment.CorrelationID != "cid-event" {
		t.Fatalf("stored fulfillment = (%+v, %v), want READY with event correlation", fulfillment, found)
	}

	var inboxCount int
	if err := db.QueryRowContext(ctx, "SELECT COUNT(*) FROM fulfillment_inbox_events WHERE event_id = $1", "550e8400-e29b-41d4-a716-446655440012").Scan(&inboxCount); err != nil {
		t.Fatal(err)
	}
	if inboxCount != 1 {
		t.Fatalf("inbox count = %d, want one", inboxCount)
	}
}

func TestConsumerSkipsDuplicateEventIDBeforeProcessing(t *testing.T) {
	ctx := context.Background()
	db, repo, err := postgres.OpenSQLite(ctx, "file:fulfillment-duplicate-event-test?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	consumer := &Consumer{service: app.NewService(repo, &recordingPublisher{})}

	first, err := json.Marshal(testEvent("duplicate-event", "order.fulfillment.requested", "order-service", map[string]any{
		"orderNumber": "ORD-FIRST",
		"items":       []map[string]any{{"productCode": "SKU-1", "quantity": 1}},
	}))
	if err != nil {
		t.Fatal(err)
	}
	second, err := json.Marshal(testEvent("duplicate-event", "order.fulfillment.requested", "order-service", map[string]any{
		"orderNumber": "ORD-SECOND",
		"items":       []map[string]any{{"productCode": "SKU-2", "quantity": 1}},
	}))
	if err != nil {
		t.Fatal(err)
	}
	if err := consumer.Handle(ctx, first); err != nil {
		t.Fatal(err)
	}
	if err := consumer.Handle(ctx, second); err != nil {
		t.Fatal(err)
	}
	if _, found, err := repo.Get(ctx, "ORD-SECOND"); err != nil {
		t.Fatal(err)
	} else if found {
		t.Fatal("duplicate event was processed for a second order")
	}
	var inboxCount int
	if err := db.QueryRowContext(ctx, "SELECT COUNT(*) FROM fulfillment_inbox_events WHERE event_id = $1", "duplicate-event").Scan(&inboxCount); err != nil {
		t.Fatal(err)
	}
	if inboxCount != 1 {
		t.Fatalf("inbox count = %d, want one", inboxCount)
	}
}

func TestConsumerRecordsContractEventWithoutItemsWithoutPreparingOrder(t *testing.T) {
	ctx := context.Background()
	db, repo, err := postgres.OpenSQLite(ctx, "file:fulfillment-empty-event-test?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	consumer := &Consumer{service: app.NewService(repo, nil)}
	body, err := json.Marshal(testEvent("empty-event", "order.fulfillment.requested", "order-service", map[string]any{
		"orderNumber": "ORD-EMPTY-EVENT",
		"items":       []any{},
	}))
	if err != nil {
		t.Fatal(err)
	}
	if err := consumer.Handle(ctx, body); err != nil {
		t.Fatalf("Handle() error = %v, want valid inbox-only event", err)
	}
	var inboxCount int
	if err := db.QueryRowContext(ctx, "SELECT COUNT(*) FROM fulfillment_inbox_events WHERE event_id = $1", "empty-event").Scan(&inboxCount); err != nil {
		t.Fatal(err)
	}
	if inboxCount != 1 {
		t.Fatalf("inbox count = %d, want one", inboxCount)
	}
	if _, found, err := repo.Get(ctx, "ORD-EMPTY-EVENT"); err != nil {
		t.Fatal(err)
	} else if found {
		t.Fatal("event without items created a fulfillment")
	}
}

func TestConsumerRejectsOversizedEventBody(t *testing.T) {
	consumer := &Consumer{}
	err := consumer.Handle(context.Background(), make([]byte, MaxEventBodyBytes+1))
	if !errors.Is(err, domain.ErrInvalidInput) {
		t.Fatalf("Handle() error = %v, want invalid input for oversized body", err)
	}
}

func TestBuildEnvelopeUsesCanonicalEventTypesAndRoutingKeys(t *testing.T) {
	for _, testCase := range []struct {
		status     string
		eventType  string
		routingKey string
	}{
		{status: "READY", eventType: "order.fulfillment.completed", routingKey: "order.fulfillment.completed.v1"},
		{status: "FAILED", eventType: "order.fulfillment.failed", routingKey: "order.fulfillment.failed.v1"},
	} {
		t.Run(testCase.status, func(t *testing.T) {
			event, routingKey, err := BuildEnvelope(domain.Fulfillment{
				FulfillmentID: "ful-1",
				OrderNumber:   "ORD-1",
				Status:        testCase.status,
				Message:       "result",
				CorrelationID: "cid-1",
			}, "550e8400-e29b-41d4-a716-446655440013", time.Date(2026, 12, 7, 20, 0, 0, 0, time.UTC))
			if err != nil {
				t.Fatal(err)
			}
			if event.EventType != testCase.eventType || event.EventVersion != "v1" || event.Producer != ProducerName {
				t.Fatalf("event = %+v, want canonical event type/version/producer", event)
			}
			if routingKey != testCase.routingKey {
				t.Fatalf("routing key = %q, want %q", routingKey, testCase.routingKey)
			}
		})
	}
}

func testEvent(eventID, eventType, producer string, payload any) Envelope {
	encodedPayload, err := json.Marshal(payload)
	if err != nil {
		panic(err)
	}
	return Envelope{
		EventID:       eventID,
		EventType:     eventType,
		EventVersion:  "v1",
		OccurredAt:    "2026-12-07T20:00:00Z",
		CorrelationID: "cid-event",
		AggregateID:   "ORD-EVENT",
		Producer:      producer,
		Payload:       encodedPayload,
	}
}
