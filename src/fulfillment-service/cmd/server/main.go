package main

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"os/signal"
	"strconv"
	"syscall"
	"time"

	_ "github.com/jackc/pgx/v5/stdlib"
	"github.com/rabbitmq/amqp091-go"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/grpc"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/postgres"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/rabbitmq"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/shared/platform"
)

func main() {
	if err := run(); err != nil && !errors.Is(err, context.Canceled) {
		log.Fatal(err)
	}
}

func run() error {
	config, err := platform.LoadConfig()
	if err != nil {
		return fmt.Errorf("load configuration: %w", err)
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	dependencies, err := openDependencies(ctx, config)
	if err != nil {
		return err
	}
	defer dependencies.Close()
	return serve(ctx, dependencies, config.GRPCAddress)
}

type runtimeDependencies struct {
	database         *sql.DB
	connection       *amqp091.Connection
	publisherChannel *amqp091.Channel
	consumerChannel  *amqp091.Channel
	service          *app.Service
	consumer         *rabbitmq.Consumer
}

func openDependencies(ctx context.Context, config platform.Config) (_ *runtimeDependencies, err error) {
	maxRetries := 3
	if value := os.Getenv("MESSAGING_MAX_RETRIES"); value != "" {
		maxRetries, err = strconv.Atoi(value)
		if err != nil || maxRetries < 0 {
			return nil, errors.New("MESSAGING_MAX_RETRIES must be a nonnegative integer")
		}
	}
	dependencies := &runtimeDependencies{}
	defer func() {
		if err != nil {
			dependencies.Close()
		}
	}()
	dependencies.database, err = sql.Open("pgx", config.DatabaseURL)
	if err != nil {
		return nil, fmt.Errorf("open postgres: %w", err)
	}
	dependencies.database.SetMaxOpenConns(10)
	dependencies.database.SetMaxIdleConns(5)
	startupCtx, cancelStartup := context.WithTimeout(ctx, 10*time.Second)
	defer cancelStartup()
	if err = dependencies.database.PingContext(startupCtx); err != nil {
		return nil, fmt.Errorf("connect postgres: %w", err)
	}
	if err = postgres.EnsurePostgresInboxColumns(startupCtx, dependencies.database); err != nil {
		return nil, fmt.Errorf("ensure postgres inbox columns: %w", err)
	}
	dependencies.connection, err = amqp091.Dial(config.RabbitMQURL)
	if err != nil {
		return nil, fmt.Errorf("connect rabbitmq: %w", err)
	}
	dependencies.publisherChannel, err = dependencies.connection.Channel()
	if err != nil {
		return nil, fmt.Errorf("open rabbitmq publisher channel: %w", err)
	}
	publisher, err := rabbitmq.NewPublisher(dependencies.publisherChannel, os.Getenv("MESSAGING_RETRY_EXCHANGE"))
	if err != nil {
		return nil, err
	}
	dependencies.consumerChannel, err = dependencies.connection.Channel()
	if err != nil {
		return nil, fmt.Errorf("open rabbitmq consumer channel: %w", err)
	}
	dependencies.service = app.NewService(postgres.NewSQLRepository(dependencies.database), publisher)
	dependencies.consumer, err = rabbitmq.NewConsumer(dependencies.consumerChannel, dependencies.service, publisher, rabbitmq.RetryPolicy{MaxRetries: maxRetries})
	if err != nil {
		return nil, err
	}
	return dependencies, nil
}

func (d *runtimeDependencies) Close() {
	if d.consumerChannel != nil {
		_ = d.consumerChannel.Close()
	}
	if d.publisherChannel != nil {
		_ = d.publisherChannel.Close()
	}
	if d.connection != nil {
		_ = d.connection.Close()
	}
	if d.database != nil {
		_ = d.database.Close()
	}
}

func serve(ctx context.Context, dependencies *runtimeDependencies, address string) error {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	listener, err := net.Listen("tcp", address)
	if err != nil {
		return fmt.Errorf("listen on %s: %w", address, err)
	}
	defer listener.Close()

	// Endpoint HTTP de salud para el panel de monitoreo (sin publicarlo en el host).
	healthAddress := os.Getenv("HEALTH_HTTP_ADDR")
	if healthAddress == "" {
		healthAddress = ":9091"
	}
	healthServer := &http.Server{Addr: healthAddress, Handler: healthHandler()}
	healthDone := make(chan error, 1)
	go func() { healthDone <- healthServer.ListenAndServe() }()
	defer healthServer.Close()

	server := grpc.NewServer(dependencies.service)
	consumerDone := make(chan error, 1)
	go func() { consumerDone <- dependencies.consumer.Run(ctx) }()
	serverDone := make(chan error, 1)
	go func() { serverDone <- server.Serve(listener) }()
	go runOutboxDispatcher(ctx, dependencies.service)
	log.Printf("fulfillment-service listening on %s (health %s)", address, healthAddress)

	select {
	case <-ctx.Done():
		server.SetNotServing()
		server.GracefulStop()
		return ctx.Err()
	case err := <-healthDone:
		server.SetNotServing()
		server.Stop()
		if err != nil && !errors.Is(err, http.ErrServerClosed) {
			return fmt.Errorf("serve health endpoint: %w", err)
		}
		return nil
	case err := <-serverDone:
		server.SetNotServing()
		if err != nil {
			return fmt.Errorf("serve gRPC: %w", err)
		}
		return nil
	case err := <-consumerDone:
		server.SetNotServing()
		if err != nil && !errors.Is(err, context.Canceled) {
			server.Stop()
			return fmt.Errorf("consume RabbitMQ events: %w", err)
		}
		server.GracefulStop()
		return err
	}
}

// healthHandler expone /healthz mientras el proceso sirve; el panel de monitoreo
// lo consulta para saber si fulfillment-service (Go) está disponible.
func healthHandler() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"status":"ok"}`))
	})
	return mux
}

func runOutboxDispatcher(ctx context.Context, service *app.Service) {
	ticker := time.NewTicker(time.Second)
	defer ticker.Stop()
	for {
		if err := service.DispatchPending(ctx); err != nil && !errors.Is(err, context.Canceled) {
			log.Printf("dispatch fulfillment outbox: %v", err)
		}
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
		}
	}
}
