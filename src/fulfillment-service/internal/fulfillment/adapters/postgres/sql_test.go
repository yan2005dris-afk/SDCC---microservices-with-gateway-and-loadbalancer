package postgres_test

import (
	"context"
	"database/sql"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"testing"
	"time"

	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/postgres"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
)

func TestProcessEventPersistsInboxMetadata(t *testing.T) {
	ctx := context.Background()
	db, repo, err := postgres.OpenSQLite(ctx, ":memory:")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	event := domain.FulfillmentEvent{
		EventID: "event-1", EventType: "order.fulfillment.requested", CorrelationID: "cid",
		OccurredAt: time.Date(2026, 12, 8, 10, 0, 0, 0, time.UTC), AggregateID: "ORD-1",
	}
	if err := repo.ProcessEvent(ctx, event, domain.OutboxEvent{}); err != nil {
		t.Fatal(err)
	}
	var occurredAt time.Time
	var aggregateID, cid string
	if err := db.QueryRowContext(ctx, "SELECT occurred_at, aggregate_id, correlation_id FROM fulfillment_inbox_events WHERE event_id = $1", event.EventID).
		Scan(&occurredAt, &aggregateID, &cid); err != nil {
		t.Fatal(err)
	}
	if !occurredAt.Equal(event.OccurredAt) || aggregateID != event.AggregateID || cid != event.CorrelationID {
		t.Fatalf("unexpected metadata: %s %s %s", occurredAt, aggregateID, cid)
	}
}

// Regression: a database created before occurred_at/aggregate_id existed is
// upgraded idempotently at startup, so inbox inserts keep working.
func TestInitSQLiteSchemaUpgradesLegacyInboxIdempotently(t *testing.T) {
	ctx := context.Background()
	db, err := sql.Open("sqlite", ":memory:")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	db.SetMaxOpenConns(1)
	if _, err := db.ExecContext(ctx, `CREATE TABLE fulfillment_inbox_events (
		event_id TEXT PRIMARY KEY, event_type TEXT NOT NULL,
		correlation_id TEXT NOT NULL, processed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)`); err != nil {
		t.Fatal(err)
	}
	for range 2 {
		if err := postgres.InitSQLiteSchema(ctx, db); err != nil {
			t.Fatal(err)
		}
	}
	repo := postgres.NewSQLRepository(db)
	event := domain.FulfillmentEvent{
		EventID: "legacy-1", EventType: "order.fulfillment.requested", CorrelationID: "cid",
		OccurredAt: time.Date(2026, 12, 8, 10, 0, 0, 0, time.UTC), AggregateID: "ORD-9",
	}
	if err := repo.ProcessEvent(ctx, event, domain.OutboxEvent{}); err != nil {
		t.Fatal(err)
	}
}

func TestSQLiteRepositoryPersistsFulfillmentAndInboxIdempotently(t *testing.T) {
	ctx := context.Background()
	db, repo, err := postgres.OpenSQLite(ctx, "file:fulfillment-repository-test?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()

	created := domain.Fulfillment{
		FulfillmentID: "ful-1",
		OrderNumber:   "ORD-1",
		Status:        "READY",
		Message:       "prepared",
		CorrelationID: "cid-1",
		UpdatedAt:     time.Date(2026, 12, 7, 20, 0, 0, 0, time.UTC),
	}
	stored, inserted, err := repo.Create(ctx, created)
	if err != nil {
		t.Fatal(err)
	}
	if !inserted || stored.FulfillmentID != created.FulfillmentID {
		t.Fatalf("Create() = (%+v, %v), want first insertion", stored, inserted)
	}

	duplicate, inserted, err := repo.Create(ctx, domain.Fulfillment{
		FulfillmentID: "ful-duplicate",
		OrderNumber:   created.OrderNumber,
		Status:        "FAILED",
		Message:       "duplicate",
		CorrelationID: "cid-2",
		UpdatedAt:     time.Now().UTC(),
	})
	if err != nil {
		t.Fatal(err)
	}
	if inserted || duplicate.FulfillmentID != created.FulfillmentID || duplicate.Status != created.Status {
		t.Fatalf("duplicate Create() = (%+v, %v), want original fulfillment", duplicate, inserted)
	}

	loaded, found, err := repo.Get(ctx, created.OrderNumber)
	if err != nil {
		t.Fatal(err)
	}
	if !found || loaded.FulfillmentID != created.FulfillmentID || loaded.UpdatedAt.IsZero() {
		t.Fatalf("Get() = (%+v, %v), want persisted fulfillment", loaded, found)
	}

	first, err := repo.RecordInbox(ctx, "event-1", "order.payment.authorized", "cid-1")
	if err != nil {
		t.Fatal(err)
	}
	second, err := repo.RecordInbox(ctx, "event-1", "order.payment.authorized", "cid-1")
	if err != nil {
		t.Fatal(err)
	}
	if !first || second {
		t.Fatalf("RecordInbox() inserted = (%v, %v), want (true, false)", first, second)
	}
}

func TestSQLiteRepositoryStoresOutboxAtomicallyAndMarksPublished(t *testing.T) {
	ctx := context.Background()
	db, repo, err := postgres.OpenSQLite(ctx, "file:fulfillment-outbox-test?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	createdAt := time.Date(2026, 12, 8, 0, 0, 0, 0, time.UTC)
	event := domain.OutboxEvent{
		EventID:    "outbox-event-1",
		OccurredAt: createdAt,
		Fulfillment: domain.Fulfillment{
			FulfillmentID: "ful-outbox-1",
			OrderNumber:   "ORD-OUTBOX",
			Status:        "READY",
			Message:       "prepared",
			CorrelationID: "cid-outbox",
			UpdatedAt:     createdAt,
		},
	}
	if _, created, err := repo.CreateWithOutbox(ctx, event); err != nil {
		t.Fatal(err)
	} else if !created {
		t.Fatal("CreateWithOutbox() created = false, want first insertion")
	}
	pending, err := repo.PendingOutbox(ctx, 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(pending) != 1 || pending[0].EventID != event.EventID || pending[0].Fulfillment.OrderNumber != event.Fulfillment.OrderNumber {
		t.Fatalf("PendingOutbox() = %+v, want the persisted fulfillment event", pending)
	}
	if err := repo.MarkOutboxPublished(ctx, event.EventID, createdAt.Add(time.Second)); err != nil {
		t.Fatal(err)
	}
	pending, err = repo.PendingOutbox(ctx, 10)
	if err != nil {
		t.Fatal(err)
	}
	if len(pending) != 0 {
		t.Fatalf("PendingOutbox() after publish = %+v, want empty", pending)
	}

	failedEvent := domain.FulfillmentEvent{EventID: "inbox-rollback", EventType: "order.fulfillment.requested", CorrelationID: "cid-rollback"}
	failedOutbox := domain.OutboxEvent{
		EventID:    event.EventID,
		OccurredAt: createdAt,
		Fulfillment: domain.Fulfillment{
			FulfillmentID: "ful-rollback",
			OrderNumber:   "ORD-ROLLBACK",
			Status:        "READY",
			Message:       "prepared",
			CorrelationID: "cid-rollback",
			UpdatedAt:     createdAt,
		},
	}
	if err := repo.ProcessEvent(ctx, failedEvent, failedOutbox); err == nil {
		t.Fatal("ProcessEvent() error = nil, want duplicate outbox event ID error")
	}
	if _, found, err := repo.Get(ctx, failedOutbox.Fulfillment.OrderNumber); err != nil {
		t.Fatal(err)
	} else if found {
		t.Fatal("fulfillment persisted although its outbox insert failed")
	}
	var inboxCount int
	if err := db.QueryRowContext(ctx, "SELECT COUNT(*) FROM fulfillment_inbox_events WHERE event_id = $1", failedEvent.EventID).Scan(&inboxCount); err != nil {
		t.Fatal(err)
	}
	if inboxCount != 0 {
		t.Fatalf("inbox count after rollback = %d, want zero", inboxCount)
	}
}

func TestFulfillmentMigrationMatchesDockerSchema(t *testing.T) {
	_, sourceFile, _, ok := runtime.Caller(0)
	if !ok {
		t.Fatal("runtime.Caller() did not return this test file path")
	}
	packageDirectory := filepath.Dir(sourceFile)
	migrationPath := filepath.Join(packageDirectory, "..", "..", "..", "..", "db", "migrations", "20261207000000_init_fulfillment.sql")
	dockerSchemaPath := filepath.Join(packageDirectory, "..", "..", "..", "..", "..", "..", "docker", "postgres", "02-init-schemas.sql")
	migration, err := os.ReadFile(migrationPath)
	if err != nil {
		t.Fatal(err)
	}
	dockerSchema, err := os.ReadFile(dockerSchemaPath)
	if err != nil {
		t.Fatal(err)
	}
	tablePattern := regexp.MustCompile(`(?is)CREATE TABLE IF NOT EXISTS (fulfillments|fulfillment_inbox_events|fulfillment_outbox_events)\s*\(.*?\);`)
	normalize := func(contents []byte) map[string]string {
		definitions := make(map[string]string)
		for _, definition := range tablePattern.FindAllString(string(contents), -1) {
			fields := strings.Fields(strings.ToLower(definition))
			definitions[fields[5]] = strings.Join(fields, " ")
		}
		return definitions
	}
	want := normalize(migration)
	got := normalize(dockerSchema)
	for _, table := range []string{"fulfillments", "fulfillment_inbox_events", "fulfillment_outbox_events"} {
		if want[table] == "" {
			t.Fatalf("migration is missing table definition %q", table)
		}
		if got[table] != want[table] {
			t.Errorf("Docker schema definition for %s does not match migration\nDocker: %s\nMigration: %s", table, got[table], want[table])
		}
	}
}
