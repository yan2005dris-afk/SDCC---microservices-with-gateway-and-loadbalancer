package grpc_test

import (
	"context"
	"net"
	"testing"

	fulfillmentgrpc "github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/grpc"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/adapters/postgres"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	fulfillmentv1 "github.com/yan2005dris-afk/sdcc/fulfillment/proto/v1"
	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/health/grpc_health_v1"
	"google.golang.org/grpc/metadata"
	"google.golang.org/grpc/status"
	"google.golang.org/grpc/test/bufconn"
)

func TestFulfillmentGRPCService(t *testing.T) {
	db, repo, err := postgres.OpenSQLite(context.Background(), "file:fulfillment-grpc-test?mode=memory&cache=shared")
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()

	listener := bufconn.Listen(1024 * 1024)
	server := fulfillmentgrpc.NewServer(app.NewService(repo, nil))
	go func() {
		_ = server.Serve(listener)
	}()
	t.Cleanup(func() {
		server.Stop()
		_ = listener.Close()
	})

	connection, err := grpc.NewClient("passthrough:///bufconn",
		grpc.WithContextDialer(func(context.Context, string) (net.Conn, error) { return listener.Dial() }),
		grpc.WithTransportCredentials(insecure.NewCredentials()),
	)
	if err != nil {
		t.Fatal(err)
	}
	defer connection.Close()
	client := fulfillmentv1.NewFulfillmentServiceClient(connection)

	callCtx := metadata.NewOutgoingContext(context.Background(), metadata.Pairs("x-correlation-id", "cid-metadata"))
	prepared, err := client.PrepareOrder(callCtx, &fulfillmentv1.PrepareOrderRequest{
		OrderNumber:   "ORD-GRPC",
		CorrelationId: "cid-request",
		Items:         []*fulfillmentv1.FulfillmentItem{{ProductCode: "SKU-1", Quantity: 1}},
	})
	if err != nil {
		t.Fatal(err)
	}
	if prepared.GetStatus() != fulfillmentv1.PreparationStatus_PREPARATION_STATUS_READY || prepared.GetCorrelationId() != "cid-metadata" {
		t.Fatalf("PrepareOrder() = %+v, want READY and metadata correlation ID", prepared)
	}

	retried, err := client.PrepareOrder(context.Background(), &fulfillmentv1.PrepareOrderRequest{
		OrderNumber: "ORD-GRPC",
		Items:       []*fulfillmentv1.FulfillmentItem{{ProductCode: "SKU-1", Quantity: 5}},
	})
	if err != nil {
		t.Fatal(err)
	}
	if retried.GetFulfillmentId() != prepared.GetFulfillmentId() {
		t.Fatalf("retry fulfillment ID = %q, want %q", retried.GetFulfillmentId(), prepared.GetFulfillmentId())
	}

	failed, err := client.PrepareOrder(context.Background(), &fulfillmentv1.PrepareOrderRequest{
		OrderNumber:     "ORD-GRPC-FAIL",
		CorrelationId:   "cid-fail",
		Items:           []*fulfillmentv1.FulfillmentItem{{ProductCode: "SKU-1", Quantity: 1}},
		SimulateOutcome: "FAIL",
	})
	if err != nil {
		t.Fatal(err)
	}
	if failed.GetStatus() != fulfillmentv1.PreparationStatus_PREPARATION_STATUS_FAILED {
		t.Fatalf("simulated failure status = %s, want FAILED", failed.GetStatus())
	}

	_, err = client.PrepareOrder(context.Background(), &fulfillmentv1.PrepareOrderRequest{OrderNumber: "ORD-EMPTY"})
	if status.Code(err) != codes.InvalidArgument {
		t.Fatalf("empty request status = %v, want InvalidArgument", status.Code(err))
	}
	_, err = client.GetPreparationStatus(context.Background(), &fulfillmentv1.GetPreparationStatusRequest{OrderNumber: "ORD-MISSING"})
	if status.Code(err) != codes.NotFound {
		t.Fatalf("missing status code = %v, want NotFound", status.Code(err))
	}

	healthClient := grpc_health_v1.NewHealthClient(connection)
	health, err := healthClient.Check(context.Background(), &grpc_health_v1.HealthCheckRequest{Service: fulfillmentgrpc.ServiceName})
	if err != nil {
		t.Fatal(err)
	}
	if health.GetStatus() != grpc_health_v1.HealthCheckResponse_SERVING {
		t.Fatalf("health status = %s, want SERVING", health.GetStatus())
	}

	server.SetNotServing()
	health, err = healthClient.Check(context.Background(), &grpc_health_v1.HealthCheckRequest{Service: fulfillmentgrpc.ServiceName})
	if err != nil {
		t.Fatal(err)
	}
	if health.GetStatus() != grpc_health_v1.HealthCheckResponse_NOT_SERVING {
		t.Fatalf("health status after SetNotServing() = %s, want NOT_SERVING", health.GetStatus())
	}
}
