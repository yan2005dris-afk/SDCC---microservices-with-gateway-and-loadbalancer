package rabbitmq

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/postgres"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

func newPactConsumer(t *testing.T, databaseName string) (context.Context, *Consumer) {
	t.Helper()
	ctx := context.Background()
	db, repository, err := postgres.OpenSQLite(ctx, "file:"+databaseName+"?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = db.Close() })
	return ctx, &Consumer{service: app.NewService(repository, nil)}
}

func pactDirectory(t *testing.T) string {
	t.Helper()
	directory, err := filepath.Abs(filepath.Join("..", "..", "..", "..", "..", "..", "tests", "pacts"))
	if err != nil {
		t.Fatal(err)
	}
	if err := os.MkdirAll(directory, 0o755); err != nil {
		t.Fatal(err)
	}
	return directory
}

func contractFulfillment(status string) map[string]any {
	messageText := "Order prepared successfully"
	if status == "FAILED" {
		messageText = "Order preparation failed"
	}
	fulfillment := domain.Fulfillment{
		FulfillmentID: "ful-550e8400-e29b-41d4-a716-446655440000",
		OrderNumber:   "ORD-PACT",
		Status:        status,
		Message:       messageText,
		CorrelationID: "cid-pact",
		UpdatedAt:     time.Date(2026, 12, 7, 20, 0, 0, 0, time.UTC),
	}
	eventID := "550e8400-e29b-41d4-a716-446655440000"
	if status == "FAILED" {
		eventID = "550e8400-e29b-41d4-a716-446655440001"
	}
	event, _, err := BuildEnvelope(fulfillment, eventID, time.Date(2026, 12, 7, 20, 0, 0, 0, time.UTC))
	if err != nil {
		panic(err)
	}
	encoded, err := json.Marshal(event)
	if err != nil {
		panic(err)
	}
	var message map[string]any
	if err := json.Unmarshal(encoded, &message); err != nil {
		panic(err)
	}
	return message
}
