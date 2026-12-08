package app

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/ports"
)

type Service struct {
	repository ports.Repository
	publisher  ports.EventPublisher
	now        func() time.Time
	newID      func() string
}

func NewService(repository ports.Repository, publisher ports.EventPublisher) *Service {
	return &Service{
		repository: repository,
		publisher:  publisher,
		now:        func() time.Time { return time.Now().UTC() },
		newID:      uuid.NewString,
	}
}

func (s *Service) PrepareOrder(ctx context.Context, input domain.PrepareInput) (domain.Fulfillment, error) {
	fulfillment, err := s.newFulfillment(input)
	if err != nil {
		return domain.Fulfillment{}, err
	}
	event := domain.OutboxEvent{EventID: s.newID(), OccurredAt: s.now(), Fulfillment: fulfillment}
	stored, _, err := s.repository.CreateWithOutbox(ctx, event)
	if err != nil {
		return domain.Fulfillment{}, fmt.Errorf("persist fulfillment: %w", err)
	}
	if err := s.DispatchPending(ctx); err != nil {
		return stored, fmt.Errorf("publish fulfillment result: %w", err)
	}
	return stored, nil
}

func (s *Service) newFulfillment(input domain.PrepareInput) (domain.Fulfillment, error) {
	if err := input.NormalizeAndValidate(); err != nil {
		return domain.Fulfillment{}, err
	}
	if input.CorrelationID == "" {
		input.CorrelationID = s.newID()
	}
	fulfillment := domain.Fulfillment{
		FulfillmentID: s.newID(),
		OrderNumber:   input.OrderNumber,
		Status:        "READY",
		Message:       "Order prepared successfully",
		CorrelationID: input.CorrelationID,
		UpdatedAt:     s.now(),
	}
	if strings.EqualFold(strings.TrimSpace(input.SimulateOutcome), "FAIL") {
		fulfillment.Status = "FAILED"
		fulfillment.Message = "Order preparation failed"
	}
	return fulfillment, nil
}

func (s *Service) DispatchPending(ctx context.Context) error {
	if s.publisher == nil {
		return nil
	}
	for {
		events, err := s.repository.PendingOutbox(ctx, 100)
		if err != nil {
			return fmt.Errorf("load fulfillment outbox: %w", err)
		}
		if len(events) == 0 {
			return nil
		}
		for _, event := range events {
			if err := s.publisher.Publish(ctx, event); err != nil {
				return fmt.Errorf("publish outbox event %s: %w", event.EventID, err)
			}
			if err := s.repository.MarkOutboxPublished(ctx, event.EventID, s.now()); err != nil {
				return fmt.Errorf("mark outbox event %s published: %w", event.EventID, err)
			}
		}
		if len(events) < 100 {
			return nil
		}
	}
}

func (s *Service) GetPreparationStatus(ctx context.Context, orderNumber string) (domain.Fulfillment, error) {
	orderNumber = strings.TrimSpace(orderNumber)
	if orderNumber == "" {
		return domain.Fulfillment{}, fmt.Errorf("%w: order_number is required", domain.ErrInvalidInput)
	}
	fulfillment, found, err := s.repository.Get(ctx, orderNumber)
	if err != nil {
		return domain.Fulfillment{}, fmt.Errorf("load fulfillment: %w", err)
	}
	if !found {
		return domain.Fulfillment{}, domain.ErrNotFound
	}
	return fulfillment, nil
}

func (s *Service) ProcessEvent(ctx context.Context, event domain.FulfillmentEvent) error {
	if strings.TrimSpace(event.EventID) == "" || strings.TrimSpace(event.EventType) == "" {
		return fmt.Errorf("%w: event_id and event_type are required", domain.ErrInvalidInput)
	}
	if strings.TrimSpace(event.OrderNumber) == "" || len(event.OrderNumber) > domain.MaxOrderNumberLength || len(event.CorrelationID) > domain.MaxCorrelationLength {
		return fmt.Errorf("%w: invalid event order_number or correlation_id", domain.ErrInvalidInput)
	}
	if len(event.Items) == 0 {
		if err := s.repository.ProcessEvent(ctx, event, domain.OutboxEvent{}); err != nil {
			return fmt.Errorf("persist fulfillment inbox event: %w", err)
		}
		if err := s.DispatchPending(ctx); err != nil {
			return fmt.Errorf("publish fulfillment result: %w", err)
		}
		return nil
	}
	fulfillment, err := s.newFulfillment(domain.PrepareInput{
		OrderNumber:     event.OrderNumber,
		CorrelationID:   event.CorrelationID,
		Items:           event.Items,
		SimulateOutcome: event.SimulateOutcome,
	})
	if err != nil {
		return fmt.Errorf("process fulfillment event: %w", err)
	}
	outboxEvent := domain.OutboxEvent{EventID: s.newID(), OccurredAt: s.now(), Fulfillment: fulfillment}
	if err := s.repository.ProcessEvent(ctx, event, outboxEvent); err != nil {
		return fmt.Errorf("persist fulfillment inbox event: %w", err)
	}
	if err := s.DispatchPending(ctx); err != nil {
		return fmt.Errorf("publish fulfillment result: %w", err)
	}
	return nil
}
