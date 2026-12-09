package postgres

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log"
	"time"

	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/ports"
	_ "modernc.org/sqlite"
)

var _ ports.Repository = (*SQLRepository)(nil)

type SQLRepository struct {
	db *sql.DB
}

func NewSQLRepository(db *sql.DB) *SQLRepository {
	return &SQLRepository{db: db}
}

func OpenSQLite(ctx context.Context, dataSource string) (*sql.DB, *SQLRepository, error) {
	db, err := sql.Open("sqlite", dataSource)
	if err != nil {
		return nil, nil, fmt.Errorf("open sqlite database: %w", err)
	}
	db.SetMaxOpenConns(1)
	if err := db.PingContext(ctx); err != nil {
		db.Close()
		return nil, nil, fmt.Errorf("connect sqlite database: %w", err)
	}
	if err := InitSQLiteSchema(ctx, db); err != nil {
		db.Close()
		return nil, nil, err
	}
	return db, NewSQLRepository(db), nil
}

func InitSQLiteSchema(ctx context.Context, db *sql.DB) error {
	const schema = `
CREATE TABLE IF NOT EXISTS fulfillments (
    fulfillment_id TEXT PRIMARY KEY,
    order_number TEXT NOT NULL UNIQUE,
    status TEXT NOT NULL,
    message TEXT NOT NULL,
    correlation_id TEXT NOT NULL,
    created_at TIMESTAMP NOT NULL,
    updated_at TIMESTAMP NOT NULL
);
CREATE TABLE IF NOT EXISTS fulfillment_inbox_events (
    event_id TEXT PRIMARY KEY,
    event_type TEXT NOT NULL,
    correlation_id TEXT NOT NULL,
    processed_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE IF NOT EXISTS fulfillment_outbox_events (
    event_id TEXT PRIMARY KEY,
    fulfillment_id TEXT NOT NULL UNIQUE,
    created_at TIMESTAMP NOT NULL,
    published_at TIMESTAMP
);`
	if _, err := db.ExecContext(ctx, schema); err != nil {
		return fmt.Errorf("initialize sqlite schema: %w", err)
	}
	sqliteExists := func(ctx context.Context, name string) (bool, error) {
		var exists bool
		err := db.QueryRowContext(ctx, "SELECT EXISTS(SELECT 1 FROM pragma_table_info('fulfillment_inbox_events') WHERE name = ?)", name).Scan(&exists)
		return exists, err
	}
	return ensureInboxColumns(ctx, db, []inboxColumnDef{
		{name: "occurred_at", clause: "occurred_at TIMESTAMP"},
		{name: "aggregate_id", clause: "aggregate_id TEXT"},
	}, sqliteExists)
}

type inboxColumnDef struct {
	name   string
	clause string // text after ADD COLUMN, dialect-specific
}

// ensureInboxColumns adds inbox metadata columns idempotently. A nil exists
// checker means the dialect supports ADD COLUMN IF NOT EXISTS in the clause.
func ensureInboxColumns(ctx context.Context, db *sql.DB, columns []inboxColumnDef, exists func(context.Context, string) (bool, error)) error {
	for _, column := range columns {
		if exists != nil {
			present, err := exists(ctx, column.name)
			if err != nil {
				return fmt.Errorf("inspect inbox schema column %s: %w", column.name, err)
			}
			if present {
				continue
			}
		}
		if _, err := db.ExecContext(ctx, "ALTER TABLE fulfillment_inbox_events ADD COLUMN "+column.clause); err != nil {
			return fmt.Errorf("migrate inbox column %s: %w", column.name, err)
		}
	}
	return nil
}

// EnsurePostgresInboxColumns upgrades pre-existing fulfillment databases
// (created before occurred_at/aggregate_id existed) at startup, mirroring
// the SQLite path. Safe to call on every boot.
func EnsurePostgresInboxColumns(ctx context.Context, db *sql.DB) error {
	return ensureInboxColumns(ctx, db, []inboxColumnDef{
		{name: "occurred_at", clause: "IF NOT EXISTS occurred_at TIMESTAMPTZ NULL"},
		{name: "aggregate_id", clause: "IF NOT EXISTS aggregate_id VARCHAR(64) NULL"},
	}, nil)
}

func (r *SQLRepository) Get(ctx context.Context, orderNumber string) (domain.Fulfillment, bool, error) {
	return getFulfillment(ctx, r.db, orderNumber)
}

func (r *SQLRepository) Create(ctx context.Context, fulfillment domain.Fulfillment) (domain.Fulfillment, bool, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("begin fulfillment transaction: %w", err)
	}
	stored, created, err := createFulfillment(ctx, tx, fulfillment)
	if err != nil {
		tx.Rollback()
		return domain.Fulfillment{}, false, err
	}
	if err := tx.Commit(); err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("commit fulfillment transaction: %w", err)
	}
	return stored, created, nil
}

func (r *SQLRepository) CreateWithOutbox(ctx context.Context, event domain.OutboxEvent) (domain.Fulfillment, bool, error) {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("begin fulfillment transaction: %w", err)
	}
	stored, created, err := createFulfillment(ctx, tx, event.Fulfillment)
	if err != nil {
		tx.Rollback()
		return domain.Fulfillment{}, false, err
	}
	if created {
		if err := insertOutbox(ctx, tx, event); err != nil {
			tx.Rollback()
			return domain.Fulfillment{}, false, err
		}
	}
	if err := tx.Commit(); err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("commit fulfillment transaction: %w", err)
	}
	return stored, created, nil
}

func (r *SQLRepository) ProcessEvent(ctx context.Context, event domain.FulfillmentEvent, outbox domain.OutboxEvent) error {
	tx, err := r.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("begin fulfillment event transaction: %w", err)
	}
	inserted, err := insertInbox(ctx, tx, event)
	if err != nil {
		tx.Rollback()
		return err
	}
	if !inserted {
		if err := tx.Commit(); err != nil {
			return fmt.Errorf("commit duplicate fulfillment event: %w", err)
		}
		log.Printf("event=deduplicated eventId=%s cid=%s", event.EventID, event.CorrelationID)
		return nil
	}
	if outbox.Fulfillment.OrderNumber != "" {
		_, created, err := createFulfillment(ctx, tx, outbox.Fulfillment)
		if err != nil {
			tx.Rollback()
			return err
		}
		if created {
			if err := insertOutbox(ctx, tx, outbox); err != nil {
				tx.Rollback()
				return err
			}
		}
	}
	if err := tx.Commit(); err != nil {
		return fmt.Errorf("commit fulfillment event transaction: %w", err)
	}
	return nil
}

func (r *SQLRepository) PendingOutbox(ctx context.Context, limit int) ([]domain.OutboxEvent, error) {
	const query = `SELECT o.event_id, o.created_at, f.fulfillment_id, f.order_number, f.status, f.message, f.correlation_id, f.updated_at
FROM fulfillment_outbox_events o JOIN fulfillments f ON f.fulfillment_id = o.fulfillment_id
WHERE o.published_at IS NULL ORDER BY o.created_at, o.event_id LIMIT $1`
	rows, err := r.db.QueryContext(ctx, query, limit)
	if err != nil {
		return nil, fmt.Errorf("query fulfillment outbox: %w", err)
	}
	defer rows.Close()
	events := make([]domain.OutboxEvent, 0)
	for rows.Next() {
		var event domain.OutboxEvent
		if err := rows.Scan(
			&event.EventID,
			&event.OccurredAt,
			&event.Fulfillment.FulfillmentID,
			&event.Fulfillment.OrderNumber,
			&event.Fulfillment.Status,
			&event.Fulfillment.Message,
			&event.Fulfillment.CorrelationID,
			&event.Fulfillment.UpdatedAt,
		); err != nil {
			return nil, fmt.Errorf("scan fulfillment outbox event: %w", err)
		}
		event.OccurredAt = event.OccurredAt.UTC()
		event.Fulfillment.UpdatedAt = event.Fulfillment.UpdatedAt.UTC()
		events = append(events, event)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("iterate fulfillment outbox: %w", err)
	}
	return events, nil
}

func (r *SQLRepository) MarkOutboxPublished(ctx context.Context, eventID string, publishedAt time.Time) error {
	if _, err := r.db.ExecContext(ctx, `UPDATE fulfillment_outbox_events SET published_at = $1
WHERE event_id = $2 AND published_at IS NULL`, publishedAt.UTC(), eventID); err != nil {
		return fmt.Errorf("mark fulfillment outbox event published: %w", err)
	}
	return nil
}

type queryRower interface {
	QueryRowContext(context.Context, string, ...any) *sql.Row
}

func getFulfillment(ctx context.Context, queryer queryRower, orderNumber string) (domain.Fulfillment, bool, error) {
	const query = `SELECT fulfillment_id, order_number, status, message, correlation_id, updated_at
FROM fulfillments WHERE order_number = $1`
	var fulfillment domain.Fulfillment
	err := queryer.QueryRowContext(ctx, query, orderNumber).Scan(
		&fulfillment.FulfillmentID,
		&fulfillment.OrderNumber,
		&fulfillment.Status,
		&fulfillment.Message,
		&fulfillment.CorrelationID,
		&fulfillment.UpdatedAt,
	)
	if errors.Is(err, sql.ErrNoRows) {
		return domain.Fulfillment{}, false, nil
	}
	if err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("query fulfillment: %w", err)
	}
	fulfillment.UpdatedAt = fulfillment.UpdatedAt.UTC()
	return fulfillment, true, nil
}

func createFulfillment(ctx context.Context, tx *sql.Tx, fulfillment domain.Fulfillment) (domain.Fulfillment, bool, error) {
	const query = `INSERT INTO fulfillments
(fulfillment_id, order_number, status, message, correlation_id, created_at, updated_at)
VALUES ($1, $2, $3, $4, $5, $6, $7)
ON CONFLICT (order_number) DO NOTHING`
	result, err := tx.ExecContext(ctx, query,
		fulfillment.FulfillmentID,
		fulfillment.OrderNumber,
		fulfillment.Status,
		fulfillment.Message,
		fulfillment.CorrelationID,
		fulfillment.UpdatedAt,
		fulfillment.UpdatedAt,
	)
	if err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("insert fulfillment: %w", err)
	}
	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return domain.Fulfillment{}, false, fmt.Errorf("check fulfillment insert: %w", err)
	}
	if rowsAffected == 1 {
		return fulfillment, true, nil
	}
	stored, found, err := getFulfillment(ctx, tx, fulfillment.OrderNumber)
	if err != nil {
		return domain.Fulfillment{}, false, err
	}
	if !found {
		return domain.Fulfillment{}, false, errors.New("conflicting fulfillment was not found")
	}
	return stored, false, nil
}

func insertOutbox(ctx context.Context, tx *sql.Tx, event domain.OutboxEvent) error {
	if _, err := tx.ExecContext(ctx, `INSERT INTO fulfillment_outbox_events (event_id, fulfillment_id, created_at)
VALUES ($1, $2, $3)`, event.EventID, event.Fulfillment.FulfillmentID, event.OccurredAt.UTC()); err != nil {
		return fmt.Errorf("insert fulfillment outbox event: %w", err)
	}
	return nil
}

func (r *SQLRepository) RecordInbox(ctx context.Context, eventID, eventType, correlationID string) (bool, error) {
	return insertInbox(ctx, r.db, domain.FulfillmentEvent{EventID: eventID, EventType: eventType, CorrelationID: correlationID})
}

func insertInbox(ctx context.Context, db interface {
	ExecContext(context.Context, string, ...any) (sql.Result, error)
}, event domain.FulfillmentEvent) (bool, error) {
	const query = `INSERT INTO fulfillment_inbox_events (event_id, event_type, correlation_id, processed_at, occurred_at, aggregate_id)
VALUES ($1, $2, $3, $4, $5, NULLIF($6, '')) ON CONFLICT (event_id) DO NOTHING`
	var occurredAt any
	if !event.OccurredAt.IsZero() {
		occurredAt = event.OccurredAt.UTC()
	}
	result, err := db.ExecContext(ctx, query, event.EventID, event.EventType, event.CorrelationID, time.Now().UTC(), occurredAt, event.AggregateID)
	if err != nil {
		return false, fmt.Errorf("insert fulfillment inbox event: %w", err)
	}
	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return false, fmt.Errorf("check fulfillment inbox insert: %w", err)
	}
	return rowsAffected == 1, nil
}
