FROM golang:1.27-alpine AS builder

WORKDIR /workspace/fulfillment-service
COPY fulfillment-service/go.mod fulfillment-service/go.sum ./
RUN go mod download
COPY fulfillment-service/cmd/ ./cmd/
COPY fulfillment-service/internal/ ./internal/
COPY fulfillment-service/proto/ ./proto/
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /out/fulfillment-service ./cmd/server

FROM gcr.io/distroless/static-debian12:nonroot
WORKDIR /
COPY --from=builder /out/fulfillment-service /fulfillment-service
EXPOSE 9090
ENTRYPOINT ["/fulfillment-service"]