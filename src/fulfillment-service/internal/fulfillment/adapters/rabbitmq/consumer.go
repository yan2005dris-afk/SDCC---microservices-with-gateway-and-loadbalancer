package rabbitmq

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"log"

	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

const MaxEventBodyBytes = 1 << 20

type Consumer struct {
	channel *amqp091.Channel
	service *app.Service
}

func NewConsumer(channel *amqp091.Channel, service *app.Service) (*Consumer, error) {
	if _, err := channel.QueueDeclarePassive(QueueName, true, false, false, false, nil); err != nil {
		return nil, fmt.Errorf("declare fulfillment queue: %w", err)
	}
	return &Consumer{channel: channel, service: service}, nil
}

func (c *Consumer) Handle(ctx context.Context, body []byte) error {
	if len(body) > MaxEventBodyBytes {
		return fmt.Errorf("%w: event body exceeds %d bytes", domain.ErrInvalidInput, MaxEventBodyBytes)
	}
	var event Envelope
	if err := json.Unmarshal(body, &event); err != nil {
		return fmt.Errorf("decode fulfillment input event: %w", err)
	}
	if event.EventID == "" || event.EventType == "" || event.CorrelationID == "" {
		return errors.New("eventId, eventType, and correlationId are required")
	}
	if len(event.EventID) > 64 || len(event.EventType) > 100 || len(event.CorrelationID) > domain.MaxCorrelationLength {
		return fmt.Errorf("%w: event metadata exceeds supported field lengths", domain.ErrInvalidInput)
	}
	if event.Producer != "order-service" && event.Producer != "payment-service" {
		return fmt.Errorf("unexpected event producer %q", event.Producer)
	}
	switch event.EventType {
	case "order.payment.authorized", "order.fulfillment.requested":
		var payload struct {
			OrderNumber     string        `json:"orderNumber"`
			Items           []domain.Item `json:"items"`
			SimulateOutcome string        `json:"simulateOutcome"`
		}
		if err := json.Unmarshal(event.Payload, &payload); err != nil {
			return fmt.Errorf("decode fulfillment event payload: %w", err)
		}
		if payload.OrderNumber == "" {
			return errors.New("payload.orderNumber is required")
		}
		return c.service.ProcessEvent(ctx, domain.FulfillmentEvent{
			EventID:         event.EventID,
			EventType:       event.EventType,
			CorrelationID:   event.CorrelationID,
			OrderNumber:     payload.OrderNumber,
			Items:           payload.Items,
			SimulateOutcome: payload.SimulateOutcome,
		})
	default:
		return fmt.Errorf("unsupported fulfillment event type %q", event.EventType)
	}
}

func (c *Consumer) Run(ctx context.Context) error {
	deliveries, err := c.channel.ConsumeWithContext(ctx, QueueName, "", false, false, false, false, nil)
	if err != nil {
		return fmt.Errorf("consume fulfillment queue: %w", err)
	}
	for delivery := range deliveries {
		if err := c.Handle(ctx, delivery.Body); err != nil {
			log.Printf("fulfillment event rejected: %v", err)
			if nackErr := delivery.Nack(false, false); nackErr != nil {
				log.Printf("nack fulfillment event: %v", nackErr)
			}
			continue
		}
		if err := delivery.Ack(false); err != nil {
			log.Printf("ack fulfillment event: %v", err)
		}
	}
	if ctx.Err() != nil {
		return ctx.Err()
	}
	return errors.New("fulfillment queue consumer stopped")
}
