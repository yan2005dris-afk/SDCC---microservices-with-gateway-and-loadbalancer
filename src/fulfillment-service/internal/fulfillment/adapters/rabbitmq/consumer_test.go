package rabbitmq

import (
	"context"
	"encoding/json"
	"errors"
	"slices"
	"testing"
	"time"

	"github.com/rabbitmq/amqp091-go"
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

type fakeAcknowledger struct {
	calls *[]string
}

func (a fakeAcknowledger) Ack(_ uint64, multiple bool) error {
	if multiple {
		return a.Reject(0, true)
	}
	*a.calls = append(*a.calls, "ack")
	return nil
}

func (a fakeAcknowledger) Nack(_ uint64, multiple, requeue bool) error {
	if multiple {
		return a.Reject(0, true)
	}
	if requeue {
		*a.calls = append(*a.calls, "requeue")
		return nil
	}
	*a.calls = append(*a.calls, "nack")
	return nil
}

func (a fakeAcknowledger) Reject(_ uint64, _ bool) error {
	*a.calls = append(*a.calls, "unexpected settlement")
	return nil
}

type fakeRetryPublisher struct {
	calls *[]string
	queue string
	count int
	fail  bool
}

func (p *fakeRetryPublisher) PublishRetry(_ context.Context, queue string, _ amqp091.Delivery, count int, _ error) error {
	*p.calls = append(*p.calls, "publish")
	p.queue, p.count = queue, count
	if p.fail {
		return errors.New("unroutable")
	}
	return nil
}

func assertSettlement(t *testing.T, err error, count int, fail bool, wantCount int, wantAck bool) {
	t.Helper()
	var calls []string
	retry := &fakeRetryPublisher{calls: &calls, fail: fail}
	c := &Consumer{retry: retry, policy: RetryPolicy{MaxRetries: 3}}
	c.settle(context.Background(), amqp091.Delivery{
		Acknowledger: fakeAcknowledger{calls: &calls}, Headers: amqp091.Table{RetryCountHeader: count},
	}, err)
	var want []string
	if wantCount > 0 {
		want = append(want, "publish")
		if retry.queue != QueueName {
			t.Errorf("retry queue = %q, want %q", retry.queue, QueueName)
		}
	}
	if wantAck {
		want = append(want, "ack")
	} else {
		want = append(want, "nack")
	}
	if !slices.Equal(calls, want) || retry.count != wantCount {
		t.Fatalf("settlement = %v (retry count %d), want %v (retry count %d)", calls, retry.count, want, wantCount)
	}
}

func TestSettleAcksOnSuccess(t *testing.T) {
	assertSettlement(t, nil, 0, false, 0, true)
}

func TestSettleRepublishesTransientAndAcks(t *testing.T) {
	assertSettlement(t, errors.New("offline"), 0, false, 1, true)
}

func TestSettleDeadLettersWhenRetriesExhausted(t *testing.T) {
	assertSettlement(t, errors.New("offline"), 3, false, 0, false)
}

func TestSettleDeadLettersPermanentWithoutRepublish(t *testing.T) {
	assertSettlement(t, ErrPermanent, 0, false, 0, false)
}

func TestSettleDeadLettersWhenRetryPublishFails(t *testing.T) {
	assertSettlement(t, errors.New("offline"), 0, true, 1, false)
}

func TestSettleRequeuesWhenContextCancelled(t *testing.T) {
	var calls []string
	retry := &fakeRetryPublisher{calls: &calls}
	c := &Consumer{retry: retry, policy: RetryPolicy{MaxRetries: 3}}
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	c.settle(ctx, amqp091.Delivery{
		Acknowledger: fakeAcknowledger{calls: &calls}, Headers: amqp091.Table{RetryCountHeader: 0},
	}, errors.New("offline"))
	if !slices.Equal(calls, []string{"requeue"}) || retry.count != 0 {
		t.Fatalf("settlement = %v (retry count %d), want [requeue] without publishing", calls, retry.count)
	}
}

// Regression: Java OffsetDateTime.toString() omits seconds on whole minutes
// (e.g. 2026-12-08T10:00Z), which time.RFC3339 alone rejects.
func TestParseOccurredAtAcceptsJavaWholeMinuteAndStoresNullOnGarbage(t *testing.T) {
	want := time.Date(2026, 12, 8, 10, 0, 0, 0, time.UTC)
	if got := parseOccurredAt("2026-12-08T10:00Z", "evt-1"); !got.Equal(want) {
		t.Fatalf("parseOccurredAt(whole minute) = %v, want %v", got, want)
	}
	if got := parseOccurredAt("2026-12-08T10:00:00Z", "evt-1"); !got.Equal(want) {
		t.Fatalf("parseOccurredAt(rfc3339) = %v, want %v", got, want)
	}
	if got := parseOccurredAt("not-a-date", "evt-1"); !got.IsZero() {
		t.Fatalf("parseOccurredAt(garbage) = %v, want zero (stored as NULL)", got)
	}
}

func TestHandleWrapsInvalidJSONAsPermanent(t *testing.T) {
	if err := (&Consumer{}).Handle(context.Background(), []byte("{")); !errors.Is(err, ErrPermanent) {
		t.Fatalf("Handle() error = %v, want ErrPermanent", err)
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
