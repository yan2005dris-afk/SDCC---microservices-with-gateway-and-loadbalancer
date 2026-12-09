package grpc

import (
	"context"
	"errors"
	"log"
	"strings"

	"github.com/google/uuid"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/app"
	"github.com/yan2005dris-afk/sdcc/fulfillment/internal/fulfillment/domain"
	fulfillmentv1 "github.com/yan2005dris-afk/sdcc/fulfillment/proto/v1"
	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/health"
	healthpb "google.golang.org/grpc/health/grpc_health_v1"
	"google.golang.org/grpc/metadata"
	"google.golang.org/grpc/reflection"
	"google.golang.org/grpc/status"
)

const ServiceName = "sdcc.fulfillment.v1.FulfillmentService"

// Server wraps the gRPC server with its health service for ordered shutdown.
type Server struct {
	*grpc.Server
	healthServer *health.Server
}

type fulfillmentServer struct {
	fulfillmentv1.UnimplementedFulfillmentServiceServer
	service *app.Service
}

func NewServer(service *app.Service) *Server {
	server := grpc.NewServer()
	fulfillmentv1.RegisterFulfillmentServiceServer(server, &fulfillmentServer{service: service})
	healthServer := health.NewServer()
	healthServer.SetServingStatus("", healthpb.HealthCheckResponse_SERVING)
	healthServer.SetServingStatus(ServiceName, healthpb.HealthCheckResponse_SERVING)
	healthpb.RegisterHealthServer(server, healthServer)
	reflection.Register(server)
	return &Server{Server: server, healthServer: healthServer}
}

// SetNotServing removes this service from readiness before the server drains requests.
func (s *Server) SetNotServing() {
	s.healthServer.SetServingStatus("", healthpb.HealthCheckResponse_NOT_SERVING)
	s.healthServer.SetServingStatus(ServiceName, healthpb.HealthCheckResponse_NOT_SERVING)
}

func (s *fulfillmentServer) PrepareOrder(ctx context.Context, request *fulfillmentv1.PrepareOrderRequest) (*fulfillmentv1.PrepareOrderResponse, error) {
	cid := correlationID(ctx, request.GetCorrelationId())
	log.Printf("event=grpc.prepare_order orderNumber=%s cid=%s", request.GetOrderNumber(), cid)
	items := make([]domain.Item, 0, len(request.GetItems()))
	for _, item := range request.GetItems() {
		items = append(items, domain.Item{
			ProductCode: item.GetProductCode(),
			ProductName: item.GetProductName(),
			Quantity:    item.GetQuantity(),
		})
	}
	fulfillment, err := s.service.PrepareOrder(ctx, domain.PrepareInput{
		OrderNumber:     request.GetOrderNumber(),
		CorrelationID:   cid,
		Items:           items,
		SimulateOutcome: request.GetSimulateOutcome(),
	})
	if err != nil {
		if errors.Is(err, domain.ErrInvalidInput) {
			return nil, status.Error(codes.InvalidArgument, err.Error())
		}
		return nil, status.Error(codes.Internal, err.Error())
	}
	return response(fulfillment), nil
}

func (s *fulfillmentServer) GetPreparationStatus(ctx context.Context, request *fulfillmentv1.GetPreparationStatusRequest) (*fulfillmentv1.PrepareOrderResponse, error) {
	fulfillment, err := s.service.GetPreparationStatus(ctx, request.GetOrderNumber())
	if err != nil {
		if errors.Is(err, domain.ErrInvalidInput) {
			return nil, status.Error(codes.InvalidArgument, err.Error())
		}
		if errors.Is(err, domain.ErrNotFound) {
			return nil, status.Error(codes.NotFound, err.Error())
		}
		return nil, status.Error(codes.Internal, err.Error())
	}
	return response(fulfillment), nil
}

func correlationID(ctx context.Context, requestID string) string {
	if incoming, ok := metadata.FromIncomingContext(ctx); ok {
		if values := incoming.Get("x-correlation-id"); len(values) > 0 && strings.TrimSpace(values[0]) != "" {
			return strings.TrimSpace(values[0])
		}
	}
	if requestID = strings.TrimSpace(requestID); requestID != "" {
		return requestID
	}
	return uuid.NewString()
}

func response(fulfillment domain.Fulfillment) *fulfillmentv1.PrepareOrderResponse {
	statusValue := fulfillmentv1.PreparationStatus_PREPARATION_STATUS_READY
	if fulfillment.Status == "FAILED" {
		statusValue = fulfillmentv1.PreparationStatus_PREPARATION_STATUS_FAILED
	}
	return &fulfillmentv1.PrepareOrderResponse{
		FulfillmentId: fulfillment.FulfillmentID,
		OrderNumber:   fulfillment.OrderNumber,
		Status:        statusValue,
		Message:       fulfillment.Message,
		CorrelationId: fulfillment.CorrelationID,
		UpdatedAt:     fulfillment.UpdatedAt.UTC().Format("2006-01-02T15:04:05.999999999Z07:00"),
	}
}
