package rabbitmq

import (
	"context"
	"encoding/json"
	"testing"
	"time"

	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

type fakePublisherChannel struct {
	confirmations chan amqp091.Confirmation
	returns       chan amqp091.Return
	publication   amqp091.Publishing
	mandatory     bool
	ack           bool
	unroutable    bool
	acks          []bool
	unroutableAt  map[int]bool
	publishCount  int
}

func (c *fakePublisherChannel) ExchangeDeclare(string, string, bool, bool, bool, bool, amqp091.Table) error {
	return nil
}

func (c *fakePublisherChannel) Confirm(bool) error { return nil }

func (c *fakePublisherChannel) NotifyPublish(confirmations chan amqp091.Confirmation) chan amqp091.Confirmation {
	c.confirmations = confirmations
	return confirmations
}

func (c *fakePublisherChannel) NotifyReturn(returns chan amqp091.Return) chan amqp091.Return {
	c.returns = returns
	return returns
}

func (c *fakePublisherChannel) PublishWithContext(_ context.Context, _, routingKey string, mandatory, _ bool, publication amqp091.Publishing) error {
	c.publishCount++
	c.publication = publication
	c.mandatory = mandatory
	if c.unroutable || c.unroutableAt[c.publishCount] {
		c.returns <- amqp091.Return{RoutingKey: routingKey, ReplyText: "NO_ROUTE"}
	}
	ack := c.ack
	if c.publishCount <= len(c.acks) {
		ack = c.acks[c.publishCount-1]
	}
	c.confirmations <- amqp091.Confirmation{Ack: ack, DeliveryTag: uint64(c.publishCount)}
	return nil
}

func TestPublisherConsumesConfirmationAfterUnroutableMessage(t *testing.T) {
	channel := &fakePublisherChannel{
		acks:         []bool{true, false},
		unroutableAt: map[int]bool{1: true},
	}
	publisher, err := NewPublisher(channel)
	if err != nil {
		t.Fatal(err)
	}
	event := domain.OutboxEvent{
		EventID: "stable-event-id",
		Fulfillment: domain.Fulfillment{
			FulfillmentID: "ful-1",
			OrderNumber:   "ORD-1",
			Status:        "READY",
			CorrelationID: "cid-1",
		},
	}
	if err := publisher.Publish(context.Background(), event); err == nil {
		t.Fatal("first Publish() error = nil, want unroutable error")
	}
	if err := publisher.Publish(context.Background(), event); err == nil {
		t.Fatal("second Publish() error = nil, want its negative broker confirmation")
	}
}

func TestPublisherConfirmsAndDetectsUnroutableEvents(t *testing.T) {
	outbox := domain.OutboxEvent{
		EventID:    "stable-event-id",
		OccurredAt: time.Date(2026, 12, 8, 0, 0, 0, 0, time.UTC),
		Fulfillment: domain.Fulfillment{
			FulfillmentID: "ful-1",
			OrderNumber:   "ORD-1",
			Status:        "READY",
			Message:       "prepared",
			CorrelationID: "cid-1",
		},
	}
	for _, testCase := range []struct {
		name       string
		ack        bool
		unroutable bool
		wantError  bool
	}{
		{name: "confirmed", ack: true},
		{name: "unroutable", ack: true, unroutable: true, wantError: true},
		{name: "negative confirmation", wantError: true},
	} {
		t.Run(testCase.name, func(t *testing.T) {
			channel := &fakePublisherChannel{ack: testCase.ack, unroutable: testCase.unroutable}
			publisher, err := NewPublisher(channel)
			if err != nil {
				t.Fatal(err)
			}
			err = publisher.Publish(context.Background(), outbox)
			if (err != nil) != testCase.wantError {
				t.Fatalf("Publish() error = %v, wantError %v", err, testCase.wantError)
			}
			if !channel.mandatory {
				t.Fatal("PublishWithContext mandatory = false, want unroutable detection")
			}
			var envelope Envelope
			if err := json.Unmarshal(channel.publication.Body, &envelope); err != nil {
				t.Fatal(err)
			}
			if envelope.EventID != outbox.EventID {
				t.Fatalf("eventId = %q, want stable outbox id %q", envelope.EventID, outbox.EventID)
			}
		})
	}
}
