package domain

import (
	"errors"
	"fmt"
	"strings"
	"time"
)

var (
	ErrNotFound     = errors.New("fulfillment not found")
	ErrInvalidInput = errors.New("invalid fulfillment request")
)

const (
	MaxOrderNumberLength = 64
	MaxCorrelationLength = 128
	MaxProductCodeLength = 50
	MaxProductNameLength = 150
	MaxItemsPerOrder     = 100
	MaxItemQuantity      = 1_000_000
)

type Item struct {
	ProductCode string `json:"productCode"`
	ProductName string `json:"productName"`
	Quantity    int32  `json:"quantity"`
}

type Fulfillment struct {
	FulfillmentID string    `json:"fulfillmentId"`
	OrderNumber   string    `json:"orderNumber"`
	Status        string    `json:"status"`
	Message       string    `json:"message"`
	CorrelationID string    `json:"correlationId"`
	UpdatedAt     time.Time `json:"updatedAt"`
}

type PrepareInput struct {
	OrderNumber     string
	CorrelationID   string
	Items           []Item
	SimulateOutcome string
}

type FulfillmentEvent struct {
	EventID         string
	EventType       string
	CorrelationID   string
	OccurredAt      time.Time
	AggregateID     string
	OrderNumber     string
	Items           []Item
	SimulateOutcome string
}

type OutboxEvent struct {
	EventID     string
	OccurredAt  time.Time
	Fulfillment Fulfillment
}

func (input *PrepareInput) NormalizeAndValidate() error {
	input.OrderNumber = strings.TrimSpace(input.OrderNumber)
	input.CorrelationID = strings.TrimSpace(input.CorrelationID)
	if input.OrderNumber == "" {
		return fmt.Errorf("%w: order_number is required", ErrInvalidInput)
	}
	if len(input.OrderNumber) > MaxOrderNumberLength {
		return fmt.Errorf("%w: order_number exceeds %d characters", ErrInvalidInput, MaxOrderNumberLength)
	}
	if len(input.CorrelationID) > MaxCorrelationLength {
		return fmt.Errorf("%w: correlation_id exceeds %d characters", ErrInvalidInput, MaxCorrelationLength)
	}
	if len(input.Items) == 0 {
		return fmt.Errorf("%w: at least one item is required", ErrInvalidInput)
	}
	if len(input.Items) > MaxItemsPerOrder {
		return fmt.Errorf("%w: at most %d items are allowed", ErrInvalidInput, MaxItemsPerOrder)
	}
	for index, item := range input.Items {
		if strings.TrimSpace(item.ProductCode) == "" || item.Quantity <= 0 {
			return fmt.Errorf("%w: item %d requires product_code and positive quantity", ErrInvalidInput, index)
		}
		if len(strings.TrimSpace(item.ProductCode)) > MaxProductCodeLength {
			return fmt.Errorf("%w: item %d product_code exceeds %d characters", ErrInvalidInput, index, MaxProductCodeLength)
		}
		if len(item.ProductName) > MaxProductNameLength {
			return fmt.Errorf("%w: item %d product_name exceeds %d characters", ErrInvalidInput, index, MaxProductNameLength)
		}
		if item.Quantity > MaxItemQuantity {
			return fmt.Errorf("%w: item %d quantity exceeds %d", ErrInvalidInput, index, MaxItemQuantity)
		}
	}
	return nil
}
