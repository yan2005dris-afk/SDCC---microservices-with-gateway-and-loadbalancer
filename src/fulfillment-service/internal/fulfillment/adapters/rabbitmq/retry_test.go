package rabbitmq

import (
	"encoding/json"
	"errors"
	"testing"

	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

func TestRetryCountParsesNumericAndStringHeaders(t *testing.T) {
	for _, tc := range []struct {
		value any
		want  int
	}{
		{int(1), 1}, {int8(2), 2}, {int16(3), 3}, {int32(4), 4}, {int64(5), 5}, {"6", 6},
		{nil, 0}, {"invalid", 0}, {-1, 0},
	} {
		if got := RetryCount(amqp091.Table{RetryCountHeader: tc.value}); got != tc.want {
			t.Errorf("RetryCount(%v) = %d, want %d", tc.value, got, tc.want)
		}
	}
}

func TestIsPermanentClassifiesDecodeValidationAndInvalidInput(t *testing.T) {
	for _, tc := range []struct {
		err  error
		want bool
	}{
		{&json.SyntaxError{}, true}, {&json.UnmarshalTypeError{}, true},
		{permanent(errors.New("required")), true}, {domain.ErrInvalidInput, true},
		{errors.New("offline"), false},
	} {
		if got := IsPermanent(tc.err); got != tc.want {
			t.Errorf("IsPermanent(%T) = %v, want %v", tc.err, got, tc.want)
		}
	}
}

func TestRetryPolicyDecide(t *testing.T) {
	for _, tc := range []struct {
		err   error
		count int
		want  Decision
	}{
		{errors.New("offline"), 0, DecisionRetry}, {errors.New("offline"), 3, DecisionDeadLetter},
		{domain.ErrInvalidInput, 0, DecisionDeadLetter},
	} {
		if got := (RetryPolicy{MaxRetries: 3}).Decide(tc.err, tc.count); got != tc.want {
			t.Errorf("Decide(%v, %d) = %v, want %v", tc.err, tc.count, got, tc.want)
		}
	}
}
