package ports

import (
	"context"
	"time"

	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

type Repository interface {
	Get(context.Context, string) (domain.Fulfillment, bool, error)
	CreateWithOutbox(context.Context, domain.OutboxEvent) (domain.Fulfillment, bool, error)
	ProcessEvent(context.Context, domain.FulfillmentEvent, domain.OutboxEvent) error
	PendingOutbox(context.Context, int) ([]domain.OutboxEvent, error)
	MarkOutboxPublished(context.Context, string, time.Time) error
}

type EventPublisher interface {
	Publish(context.Context, domain.OutboxEvent) error
}
