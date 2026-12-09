package rabbitmq

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"sync"

	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

type Publisher struct {
	channel       publisherChannel
	confirmations <-chan amqp091.Confirmation
	returns       <-chan amqp091.Return
	mu            sync.Mutex
	retryExchange string
}

type publisherChannel interface {
	ExchangeDeclare(string, string, bool, bool, bool, bool, amqp091.Table) error
	Confirm(bool) error
	NotifyPublish(chan amqp091.Confirmation) chan amqp091.Confirmation
	NotifyReturn(chan amqp091.Return) chan amqp091.Return
	PublishWithContext(context.Context, string, string, bool, bool, amqp091.Publishing) error
}

func NewPublisher(channel publisherChannel, retryExchange ...string) (*Publisher, error) {
	if err := channel.ExchangeDeclare(ExchangeName, "topic", true, false, false, false, nil); err != nil {
		return nil, fmt.Errorf("declare events exchange: %w", err)
	}
	if err := channel.Confirm(false); err != nil {
		return nil, fmt.Errorf("enable publisher confirms: %w", err)
	}
	confirmations := make(chan amqp091.Confirmation, 1)
	returns := make(chan amqp091.Return, 1)
	exchange := RetryExchangeName
	if len(retryExchange) > 0 && retryExchange[0] != "" {
		exchange = retryExchange[0]
	}
	return &Publisher{
		channel:       channel,
		confirmations: channel.NotifyPublish(confirmations),
		returns:       channel.NotifyReturn(returns),
		retryExchange: exchange,
	}, nil
}

func (p *Publisher) Publish(ctx context.Context, outbox domain.OutboxEvent) error {
	event, routingKey, err := BuildEnvelope(outbox.Fulfillment, outbox.EventID, outbox.OccurredAt)
	if err != nil {
		return fmt.Errorf("build fulfillment event: %w", err)
	}
	body, err := json.Marshal(event)
	if err != nil {
		return fmt.Errorf("encode fulfillment event: %w", err)
	}
	return p.publishConfirmed(ctx, ExchangeName, routingKey, amqp091.Publishing{
		ContentType:   "application/json",
		DeliveryMode:  amqp091.Persistent,
		CorrelationId: outbox.Fulfillment.CorrelationID,
		Timestamp:     outbox.OccurredAt.UTC(),
		Body:          body,
	})
}

func (p *Publisher) PublishRetry(ctx context.Context, sourceQueue string, d amqp091.Delivery, nextCount int, cause error) error {
	headers := make(amqp091.Table, len(d.Headers)+2)
	for key, value := range d.Headers {
		headers[key] = value
	}
	errorText := []rune(cause.Error())
	if len(errorText) > 256 {
		errorText = errorText[:256]
	}
	headers[RetryCountHeader] = int64(nextCount)
	headers[LastErrorHeader] = string(errorText)
	return p.publishConfirmed(ctx, p.retryExchange, sourceQueue, amqp091.Publishing{
		Headers: headers, ContentType: d.ContentType, DeliveryMode: amqp091.Persistent,
		MessageId: d.MessageId, CorrelationId: d.CorrelationId, Timestamp: d.Timestamp, Body: d.Body,
	})
}

func (p *Publisher) publishConfirmed(ctx context.Context, exchange, routingKey string, msg amqp091.Publishing) error {
	p.mu.Lock()
	defer p.mu.Unlock()
	if err := p.channel.PublishWithContext(ctx, exchange, routingKey, true, false, msg); err != nil {
		return fmt.Errorf("publish %s: %w", routingKey, err)
	}
	var returnText string
	returnedMessage := false
	for {
		select {
		case returned, ok := <-p.returns:
			if !ok {
				return errors.New("rabbitmq return listener closed before publish confirmation")
			}
			returnText = returned.ReplyText
			returnedMessage = true
		case confirmation, ok := <-p.confirmations:
			if !ok {
				return errors.New("rabbitmq confirmation listener closed")
			}
			select {
			case returned, ok := <-p.returns:
				if !ok {
					return errors.New("rabbitmq return listener closed before publish confirmation")
				}
				returnText = returned.ReplyText
				returnedMessage = true
			default:
			}
			if returnedMessage {
				return fmt.Errorf("publish %s was unroutable: %s", routingKey, returnText)
			}
			if !confirmation.Ack {
				return fmt.Errorf("rabbitmq negatively acknowledged %s", routingKey)
			}
			return nil
		}
	}
}
