package rabbitmq

import (
	"encoding/json"
	"time"

	"github.com/google/uuid"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

const (
	ExchangeName = "sdcc.orders.events"
	QueueName    = "orders.fulfillment.queue"
	ProducerName = "fulfillment-service"
)

type Envelope struct {
	EventID       string          `json:"eventId"`
	EventType     string          `json:"eventType"`
	EventVersion  string          `json:"eventVersion"`
	OccurredAt    string          `json:"occurredAt"`
	CorrelationID string          `json:"correlationId"`
	AggregateID   string          `json:"aggregateId"`
	Producer      string          `json:"producer"`
	Payload       json.RawMessage `json:"payload"`
}

type FulfillmentPayload struct {
	OrderNumber   string `json:"orderNumber"`
	FulfillmentID string `json:"fulfillmentId"`
	Status        string `json:"status"`
	Message       string `json:"message"`
}

func BuildEnvelope(fulfillment domain.Fulfillment, eventID string, occurredAt time.Time) (Envelope, string, error) {
	eventType := "order.fulfillment.completed"
	routingKey := "order.fulfillment.completed.v1"
	if fulfillment.Status == "FAILED" {
		eventType = "order.fulfillment.failed"
		routingKey = "order.fulfillment.failed.v1"
	}
	payload, err := json.Marshal(FulfillmentPayload{
		OrderNumber:   fulfillment.OrderNumber,
		FulfillmentID: fulfillment.FulfillmentID,
		Status:        fulfillment.Status,
		Message:       fulfillment.Message,
	})
	if err != nil {
		return Envelope{}, "", err
	}
	return Envelope{
		EventID:       eventID,
		EventType:     eventType,
		EventVersion:  "v1",
		OccurredAt:    occurredAt.UTC().Format(time.RFC3339Nano),
		CorrelationID: fulfillment.CorrelationID,
		AggregateID:   fulfillment.OrderNumber,
		Producer:      ProducerName,
		Payload:       payload,
	}, routingKey, nil
}

func NewEvent(fulfillment domain.Fulfillment) (Envelope, string, error) {
	return BuildEnvelope(fulfillment, uuid.NewString(), time.Now().UTC())
}
