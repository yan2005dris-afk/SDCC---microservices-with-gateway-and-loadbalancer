package rabbitmq

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"time"

	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

const MaxEventBodyBytes = 1 << 20

type Consumer struct {
	channel *amqp091.Channel
	service *app.Service
	retry   RetryPublisher
	policy  RetryPolicy
}

func NewConsumer(channel *amqp091.Channel, service *app.Service, retry RetryPublisher, policy RetryPolicy) (*Consumer, error) {
	if _, err := channel.QueueDeclarePassive(QueueName, true, false, false, false, nil); err != nil {
		return nil, fmt.Errorf("declare fulfillment queue: %w", err)
	}
	return &Consumer{channel: channel, service: service, retry: retry, policy: policy}, nil
}

func (c *Consumer) Handle(ctx context.Context, body []byte) error {
	if len(body) > MaxEventBodyBytes {
		return fmt.Errorf("%w: event body exceeds %d bytes", domain.ErrInvalidInput, MaxEventBodyBytes)
	}
	var event Envelope
	if err := json.Unmarshal(body, &event); err != nil {
		return permanent(fmt.Errorf("decode fulfillment input event: %w", err))
	}
	if event.EventID == "" || event.EventType == "" || event.CorrelationID == "" {
		return permanent(errors.New("eventId, eventType, and correlationId are required"))
	}
	if len(event.EventID) > 64 || len(event.EventType) > 100 || len(event.CorrelationID) > domain.MaxCorrelationLength || len(event.AggregateID) > 64 {
		return fmt.Errorf("%w: event metadata exceeds supported field lengths", domain.ErrInvalidInput)
	}
	if event.Producer != "order-service" && event.Producer != "payment-service" {
		return permanent(fmt.Errorf("unexpected event producer %q", event.Producer))
	}
	switch event.EventType {
	case "order.payment.authorized", "order.fulfillment.requested":
		var payload struct {
			OrderNumber     string        `json:"orderNumber"`
			Items           []domain.Item `json:"items"`
			SimulateOutcome string        `json:"simulateOutcome"`
		}
		if err := json.Unmarshal(event.Payload, &payload); err != nil {
			return permanent(fmt.Errorf("decode fulfillment event payload: %w", err))
		}
		if payload.OrderNumber == "" {
			return permanent(errors.New("payload.orderNumber is required"))
		}
		occurredAt := parseOccurredAt(event.OccurredAt, event.EventID)
		return c.service.ProcessEvent(ctx, domain.FulfillmentEvent{
			EventID:         event.EventID,
			EventType:       event.EventType,
			CorrelationID:   event.CorrelationID,
			OccurredAt:      occurredAt,
			AggregateID:     event.AggregateID,
			OrderNumber:     payload.OrderNumber,
			Items:           payload.Items,
			SimulateOutcome: payload.SimulateOutcome,
		})
	default:
		return permanent(fmt.Errorf("unsupported fulfillment event type %q", event.EventType))
	}
}

func (c *Consumer) Run(ctx context.Context) error {
	deliveries, err := c.channel.ConsumeWithContext(ctx, QueueName, "", false, false, false, false, nil)
	if err != nil {
		return fmt.Errorf("consume fulfillment queue: %w", err)
	}
	for delivery := range deliveries {
		c.settle(ctx, delivery, c.Handle(ctx, delivery.Body))
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	return errors.New("fulfillment queue consumer stopped")
}

func (c *Consumer) settle(ctx context.Context, d amqp091.Delivery, err error) {
	ack := func() {
		if ackErr := d.Ack(false); ackErr != nil {
			log.Printf("ack fulfillment event: %v", ackErr)
		}
	}
	if err == nil {
		ack()
		return
	}
	var envelope Envelope
	if len(d.Body) <= MaxEventBodyBytes {
		_ = json.Unmarshal(d.Body, &envelope)
	}
	eventID, cid := envelope.EventID, envelope.CorrelationID
	count := RetryCount(d.Headers)
	reason := "retries_exhausted"
	if c.policy.Decide(err, count) == DecisionRetry && ctx.Err() != nil {
		// Shutdown in progress: publishing the retry copy on a cancelled
		// context would fail and DLQ a message that was never really tried.
		// Requeue lets the broker redeliver it after restart instead.
		log.Printf("event=shutdown.requeue eventId=%s attempts=%d cid=%s err=%v", eventID, count, cid, err)
		if nackErr := d.Nack(false, true); nackErr != nil {
			log.Printf("nack fulfillment event: %v", nackErr)
		}
		return
	}
	if c.policy.Decide(err, count) == DecisionRetry {
		if publishErr := c.retry.PublishRetry(ctx, QueueName, d, count+1, err); publishErr == nil {
			log.Printf("event=retry.scheduled eventId=%s attempt=%d/%d cid=%s err=%v", eventID, count+1, c.policy.MaxRetries, cid, err)
			ack()
			return
		} else {
			reason = "retry_publish_failed"
			log.Printf("retry publish failed eventId=%s cid=%s err=%v", eventID, cid, publishErr)
		}
	} else if IsPermanent(err) {
		reason = "permanent"
	}
	log.Printf("event=dead_lettered reason=%s eventId=%s attempts=%d cid=%s err=%v", reason, eventID, count, cid, err)
	if nackErr := d.Nack(false, false); nackErr != nil {
		log.Printf("nack fulfillment event: %v", nackErr)
	}
}

// occurredAtLayouts accepts RFC3339 and Java OffsetDateTime.toString() output,
// which omits seconds when they are zero (e.g. 2026-12-08T10:00Z).
var occurredAtLayouts = []string{time.RFC3339Nano, "2006-01-02T15:04Z07:00"}

// parseOccurredAt returns the event timestamp, or the zero time (stored as NULL)
// when it is absent or unparseable. occurredAt is metadata, so a bad value must
// not dead-letter an otherwise valid event.
func parseOccurredAt(value, eventID string) time.Time {
	if value == "" {
		return time.Time{}
	}
	for _, layout := range occurredAtLayouts {
		if parsed, err := time.Parse(layout, value); err == nil {
			return parsed
		}
	}
	log.Printf("event=occurred_at.unparseable eventId=%s value=%q", eventID, value)
	return time.Time{}
}
