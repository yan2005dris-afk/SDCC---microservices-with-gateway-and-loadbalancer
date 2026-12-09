package rabbitmq

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"strconv"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

const (
	RetryCountHeader  = "x-retry-count"
	LastErrorHeader   = "x-last-error"
	RetryExchangeName = "sdcc.orders.retry"
)

var ErrPermanent = errors.New("permanent event failure")

func permanent(err error) error {
	return fmt.Errorf("%w: %w", ErrPermanent, err)
}

func IsPermanent(err error) bool {
	var syntax *json.SyntaxError
	var invalidType *json.UnmarshalTypeError
	var pg *pgconn.PgError
	return errors.Is(err, ErrPermanent) || errors.Is(err, domain.ErrInvalidInput) ||
		errors.As(err, &syntax) || errors.As(err, &invalidType) ||
		(errors.As(err, &pg) && len(pg.Code) >= 2 && pg.Code[:2] == "23")
}

func RetryCount(h amqp091.Table) int {
	switch value := h[RetryCountHeader].(type) {
	case int, int8, int16, int32, int64, string:
		count, err := strconv.Atoi(fmt.Sprint(value))
		if err == nil && count >= 0 {
			return count
		}
	}
	return 0
}

type Decision int

const (
	DecisionRetry Decision = iota
	DecisionDeadLetter
)

type RetryPolicy struct{ MaxRetries int }

func (p RetryPolicy) Decide(err error, count int) Decision {
	if IsPermanent(err) || count >= p.MaxRetries {
		return DecisionDeadLetter
	}
	return DecisionRetry
}

type RetryPublisher interface {
	PublishRetry(ctx context.Context, sourceQueue string, d amqp091.Delivery, nextCount int, cause error) error
}
