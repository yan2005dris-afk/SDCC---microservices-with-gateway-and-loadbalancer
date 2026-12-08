# Spec: [I6] Servicio Go de preparación con gRPC y Pact Contract Tests (#25)

## Objetivo
Implementar `fulfillment-service` en Go expuesto mediante gRPC (`FulfillmentService`), persistiendo el estado de preparación e inbox idempotente en `fulfillment_db`, participando en RabbitMQ como productor/consumidor de eventos de negocio, e incorporando **Pact Consumer-Driven Contract Tests** (Pact Message / V4) para validar los contratos entre consumidores y productores de microservicios.

## Especificaciones (S1..S7)

- **S1 — Contrato Protobuf y generación de código Go**:
  - Usar el contrato canónico `docs/api-contracts/proto/fulfillment.proto` (`sdcc.fulfillment.v1.FulfillmentService`).
  - Generar/integrar los stubs Go (`PrepareOrder` y `GetPreparationStatus`) en `src/fulfillment-service/proto/v1` y documentar el comando reproducible de generación (via Docker `protoc` o toolchain Go).

- **S2 — Servidor gRPC de negocio (`fulfillment-service`)**:
  - Implementar `PrepareOrder(PrepareOrderRequest) returns (PrepareOrderResponse)`:
    - Validar `order_number`, `items` y propagar `x-correlation-id` (metadata gRPC o campo `correlation_id`).
    - Soportar idempotencia por `order_number` (reintentos devuelven el resultado persistido sin duplicar efecto).
    - Soportar `simulate_outcome == "FAIL"` para pruebas controladas (retorna estado `PREPARATION_STATUS_FAILED` y/o error gRPC según contrato).
  - Implementar `GetPreparationStatus(GetPreparationStatusRequest) returns (PrepareOrderResponse)` devolviendo el estado persistido o `codes.NotFound`.
  - Habilitar gRPC Health Check (`grpc.health.v1`) y gRPC Reflection para pruebas con `grpcurl`.

- **S3 — Persistencia dedicada (`fulfillment_db`)**:
  - Agregar `fulfillment_db` en `docker/postgres/02-init-schemas.sql` (y soporte SQLite/PostgreSQL en Go para tests unitarios/integración) con tablas:
    - `fulfillments` (`fulfillment_id`, `order_number` UNIQUE, `status`, `message`, `correlation_id`, `created_at`, `updated_at`).
    - `fulfillment_inbox_events` (`event_id` UNIQUE, `event_type`, `correlation_id`, `processed_at`).

- **S4 — Integración RabbitMQ (Productor y Consumidor)**:
  - Publicar `order.fulfillment.completed.v1` y `order.fulfillment.failed.v1` en el exchange `sdcc.orders.events` con el envelope JSON estándar (`eventId`, `eventType`, `eventVersion`, `occurredAt`, `correlationId`, `aggregateId`, `producer`, `payload`).
  - Consumir eventos de `orders.fulfillment.queue` (`order.payment.authorized.v1` / `order.fulfillment.requested.v1`) con registro idempotente en `fulfillment_inbox_events` y `ACK` tras persistir.

- **S5 — Pact Consumer-Driven Contract Tests (Message / Async Contracts)**:
  - Definir pruebas de contrato Pact (Consumer-Driven) en `src/fulfillment-service` (con `pact-go/v2` / Pact V4 Message) validando:
    1. **Consumer test (`fulfillment-service` como consumidor)** de `order.payment.authorized.v1` y `order.fulfillment.requested.v1` producidos por `order-service` / `payment-service`, generando archivos `.json` de pacto en `tests/pacts/`.
    2. **Provider verification (`fulfillment-service` como productor)** de `order.fulfillment.completed.v1` y `order.fulfillment.failed.v1` contra los pactos de consumidor (ej. `order-service`).
  - Dejar la estructura `tests/pacts/` lista y reutilizable para sumar los consumidores de Java y Python en `#28`.

- **S6 — Dockerización y Compose**:
  - Crear `src/fulfillment-service/Dockerfile` (multi-stage Go).
  - Agregar el servicio `fulfillment-service` en `compose.yaml` expuesto internamente en `fulfillment-service:9090`, conectado a `postgres-primary` (`fulfillment_db`) y `rabbitmq`, usando DNS interno y variables de entorno.

- **S7 — Documentación y Verificación**:
  - Documentar comandos de prueba gRPC (`grpcurl`), ejecución de tests unitarios y Pact contract tests.
  - Verificar `go test ./...` (unitarios + Pact) y arranque limpio en Docker Compose.
