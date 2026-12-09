FROM golang:1.27-alpine AS builder

WORKDIR /workspace/fulfillment-service
COPY fulfillment-service/go.mod fulfillment-service/go.sum ./
RUN go mod download
COPY fulfillment-service/cmd/ ./cmd/
COPY fulfillment-service/internal/ ./internal/
COPY fulfillment-service/proto/ ./proto/
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/fulfillment-service ./cmd/server
# Health probe para el healthcheck de Docker (la imagen final es distroless, sin shell).
RUN CGO_ENABLED=0 go install github.com/grpc-ecosystem/grpc-health-probe@v0.4.64

FROM golang:1.27-alpine AS health-probe
RUN CGO_ENABLED=0 go install -ldflags="-s -w" github.com/grpc-ecosystem/grpc-health-probe@v0.4.56

FROM gcr.io/distroless/static-debian12:nonroot
WORKDIR /
COPY --from=builder /go/bin/grpc-health-probe /grpc-health-probe
COPY --from=builder /out/fulfillment-service /fulfillment-service
COPY --from=health-probe /go/bin/grpc-health-probe /grpc_health_probe
EXPOSE 9090
ENTRYPOINT ["/fulfillment-service"]