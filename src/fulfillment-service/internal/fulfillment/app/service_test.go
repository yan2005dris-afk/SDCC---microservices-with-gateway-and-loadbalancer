package app_test

import (
	"bytes"
	"context"
	"errors"
	"log"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

func TestOutboxDispatchLogsEventAndCorrelation(t *testing.T) {
	service := app.NewService(newTestRepository(), &testPublisher{})
	var buffer bytes.Buffer
	log.SetOutput(&buffer)
	defer log.SetOutput(os.Stderr)

	_, err := service.PrepareOrder(context.Background(), domain.PrepareInput{
		OrderNumber:   "ORD-LOG",
		CorrelationID: "cid-log",
		Items:         []domain.Item{{ProductCode: "SKU-1", Quantity: 1}},
	})
	if err != nil {
		t.Fatal(err)
	}
	output := buffer.String()
	if !strings.Contains(output, "event=outbox.published") || !strings.Contains(output, "cid=cid-log") {
		t.Fatalf("missing outbox log with correlation: %s", output)
	}
}

type testRepository struct {
	fulfillments map[string]domain.Fulfillment
	outbox       map[string]domain.OutboxEvent
	inbox        map[string]bool
	published    map[string]bool
}

func newTestRepository() *testRepository {
	return &testRepository{
		fulfillments: make(map[string]domain.Fulfillment),
		outbox:       make(map[string]domain.OutboxEvent),
		inbox:        make(map[string]bool),
		published:    make(map[string]bool),
	}
}

func (r *testRepository) Get(_ context.Context, orderNumber string) (domain.Fulfillment, bool, error) {
	fulfillment, found := r.fulfillments[orderNumber]
	return fulfillment, found, nil
}

func (r *testRepository) Create(_ context.Context, fulfillment domain.Fulfillment) (domain.Fulfillment, bool, error) {
	if current, found := r.fulfillments[fulfillment.OrderNumber]; found {
		return current, false, nil
	}
	r.fulfillments[fulfillment.OrderNumber] = fulfillment
	return fulfillment, true, nil
}

func (r *testRepository) CreateWithOutbox(ctx context.Context, event domain.OutboxEvent) (domain.Fulfillment, bool, error) {
	stored, created, err := r.Create(ctx, event.Fulfillment)
	if created {
		r.outbox[event.EventID] = event
	}
	return stored, created, err
}

func (r *testRepository) ProcessEvent(ctx context.Context, event domain.FulfillmentEvent, outbox domain.OutboxEvent) error {
	if r.inbox[event.EventID] {
		return nil
	}
	if _, _, err := r.CreateWithOutbox(ctx, outbox); err != nil {
		return err
	}
	r.inbox[event.EventID] = true
	return nil
}

func (r *testRepository) PendingOutbox(_ context.Context, _ int) ([]domain.OutboxEvent, error) {
	events := make([]domain.OutboxEvent, 0)
	for eventID, event := range r.outbox {
		if !r.published[eventID] {
			events = append(events, event)
		}
	}
	return events, nil
}

func (r *testRepository) MarkOutboxPublished(_ context.Context, eventID string, _ time.Time) error {
	r.published[eventID] = true
	return nil
}

func (r *testRepository) RecordInbox(context.Context, string, string, string) (bool, error) {
	return true, nil
}

type testPublisher struct {
	fulfillments []domain.Fulfillment
}

func (p *testPublisher) Publish(_ context.Context, event domain.OutboxEvent) error {
	p.fulfillments = append(p.fulfillments, event.Fulfillment)
	return nil
}

type retryPublisher struct {
	attempts int
}

func (p *retryPublisher) Publish(_ context.Context, _ domain.OutboxEvent) error {
	p.attempts++
	if p.attempts == 1 {
		return errors.New("temporary broker failure")
	}
	return nil
}

func TestProcessEventReturnsNilWhenDispatchFailsAfterCommit(t *testing.T) {
	repository := newTestRepository()
	publisher := &retryPublisher{}
	service := app.NewService(repository, publisher)
	event := domain.FulfillmentEvent{
		EventID: "request-1", EventType: "order.fulfillment.requested", OrderNumber: "ORD-1",
		Items: []domain.Item{{ProductCode: "SKU-1", Quantity: 2}},
	}
	if err := service.ProcessEvent(context.Background(), event); err != nil {
		t.Fatal(err)
	}
	if !repository.inbox[event.EventID] || len(repository.outbox) != 1 || len(repository.published) != 0 || publisher.attempts != 1 {
		t.Fatal("expected persisted inbox and pending outbox after one failed dispatch")
	}
}

func TestPrepareIsIdempotentAndPublishesOnlyOnce(t *testing.T) {
	repository := newTestRepository()
	publisher := &testPublisher{}
	service := app.NewService(repository, publisher)
	input := domain.PrepareInput{
		OrderNumber:   "ORD-1",
		CorrelationID: "cid-1",
		Items:         []domain.Item{{ProductCode: "SKU-1", Quantity: 2}},
	}

	first, err := service.PrepareOrder(context.Background(), input)
	if err != nil {
		t.Fatal(err)
	}
	second, err := service.PrepareOrder(context.Background(), input)
	if err != nil {
		t.Fatal(err)
	}
	if first.Status != "READY" || second.FulfillmentID != first.FulfillmentID {
		t.Fatalf("Prepare() results = (%+v, %+v), want same READY fulfillment", first, second)
	}
	if len(publisher.fulfillments) != 1 {
		t.Fatalf("publisher called %d times, want once", len(publisher.fulfillments))
	}
}

func TestPrepareSupportsSimulatedFailureAndValidatesItems(t *testing.T) {
	service := app.NewService(newTestRepository(), nil)
	failed, err := service.PrepareOrder(context.Background(), domain.PrepareInput{
		OrderNumber:     "ORD-FAIL",
		CorrelationID:   "cid-fail",
		Items:           []domain.Item{{ProductCode: "SKU-1", Quantity: 1}},
		SimulateOutcome: "FAIL",
	})
	if err != nil {
		t.Fatal(err)
	}
	if failed.Status != "FAILED" {
		t.Fatalf("status = %q, want FAILED", failed.Status)
	}

	_, err = service.PrepareOrder(context.Background(), domain.PrepareInput{OrderNumber: "ORD-EMPTY"})
	if !errors.Is(err, domain.ErrInvalidInput) {
		t.Fatalf("Prepare() error = %v, want ErrInvalidInput", err)
	}
	_, err = service.PrepareOrder(context.Background(), domain.PrepareInput{
		OrderNumber: "ORD-INVALID",
		Items:       []domain.Item{{ProductCode: "SKU-1", Quantity: 0}},
	})
	if !errors.Is(err, domain.ErrInvalidInput) {
		t.Fatalf("Prepare() error = %v, want ErrInvalidInput", err)
	}
}

func TestPrepareRetriesPublicationAfterPersistingFulfillment(t *testing.T) {
	publisher := &retryPublisher{}
	service := app.NewService(newTestRepository(), publisher)
	input := domain.PrepareInput{
		OrderNumber:   "ORD-RETRY",
		CorrelationID: "cid-retry",
		Items:         []domain.Item{{ProductCode: "SKU-1", Quantity: 1}},
	}

	if _, err := service.PrepareOrder(context.Background(), input); err == nil {
		t.Fatal("first PrepareOrder() error = nil, want transient publish failure")
	}
	if _, err := service.PrepareOrder(context.Background(), input); err != nil {
		t.Fatalf("retry PrepareOrder() error = %v, want publication recovery", err)
	}
	if publisher.attempts != 2 {
		t.Fatalf("publisher attempts = %d, want 2", publisher.attempts)
	}
}
