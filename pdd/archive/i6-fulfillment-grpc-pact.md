# Plan PDD: [I6] Servicio Go de preparación con gRPC y Pact Contract Tests (#25)

Status: done

## Resumen
Implementar el microservicio `fulfillment-service` en Go (`src/fulfillment-service/`) cumpliendo los criterios de aceptación de la issue `#25` y los contratos de `#20`, incorporando **Pact Consumer-Driven Contract Tests** (Pact Message) para validar los contratos de eventos entre microservicios.

## Pasos de Implementación

1. **Inicialización del módulo Go y stubs Protobuf (`S1`)**
   - Crear `src/fulfillment-service/go.mod` y estructura de paquetes (`cmd/server`, `internal/domain`, `internal/repository`, `internal/grpcserver`, `internal/messaging`, `proto/v1`).
   - Generar código Go desde `docs/api-contracts/proto/fulfillment.proto` (usando `protoc` en contenedor Docker si no está instalado localmente).

2. **Esquema de persistencia `fulfillment_db` (`S3`)**
   - Añadir creación de `fulfillment_db` y tablas `fulfillments` y `fulfillment_inbox_events` en `docker/postgres/02-init-schemas.sql`.
   - Implementar repositorio PostgreSQL (`pgx` o `database/sql`) e implementación en memoria/SQLite para tests unitarios rápidos.

3. **Dominio y Servidor gRPC (`S2`)**
   - Implementar lógica de preparación idempotente por `order_number`, soporte de `simulate_outcome="FAIL"`, propagación de `x-correlation-id`, `PrepareOrder` y `GetPreparationStatus`.
   - Registrar `grpc_health_v1` y `reflection` en el servidor gRPC (`:9090`).

4. **Productor y Consumidor RabbitMQ (`S4`)**
   - Implementar publicador AMQP (`amqp091-go`) hacia `sdcc.orders.events` para `order.fulfillment.completed.v1` y `order.fulfillment.failed.v1`.
   - Implementar consumidor de `orders.fulfillment.queue` con inbox idempotente (`fulfillment_inbox_events`) y `ACK` manual post-persistencia.

5. **Pact Consumer-Driven Contract Tests (`S5`)**
   - Configurar `pact-go/v2` (Message/Async Pact) en `src/fulfillment-service/internal/messaging/pact_consumer_test.go` y `pact_provider_test.go`.
   - Generar los contratos JSON en `tests/pacts/` para los eventos consumidos por `fulfillment-service` y verificar los eventos producidos por `fulfillment-service`.

6. **Docker, Compose y Documentación (`S6`, `S7`)**
   - Crear `src/fulfillment-service/Dockerfile` y registrar `fulfillment-service` en `compose.yaml`.
   - Documentar comandos `grpcurl`, regeneración `.proto` y ejecución de Pact tests en `src/fulfillment-service/README.md`.
   - Ejecutar `go test ./...` y validar build/arranque.

## Verificación
Una entrada por gate requerido; los comandos se ejecutaron localmente (sin CI). `passed` indica éxito observado.

- **S1 — requerido: sí — estado: `passed`**
  - Comando: `./src/fulfillment-service/generate-proto.sh` (desde la raíz); exit code `0`.
  - Resultado observado: stubs generados desde el `.proto` canónico.
  - Salidas: [`fulfillment.pb.go`](../../src/fulfillment-service/proto/v1/fulfillment.pb.go), [`fulfillment_grpc.pb.go`](../../src/fulfillment-service/proto/v1/fulfillment_grpc.pb.go).
- **S2 — requerido: sí — estado: `passed`**
  - Comando: `cd src/fulfillment-service && CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" go test -v ./...`; exit code `0`; `TestFulfillmentGRPCService` pasó.
  - Comando: `go run github.com/fullstorydev/grpcurl/cmd/grpcurl@v1.9.3 -plaintext -H 'x-correlation-id: cid-grpc-metadata' -d '{"orderNumber":"ORD-GRPC-E2E","correlationId":"cid-request","items":[{"productCode":"SKU-001","quantity":1}]}' localhost:9090 sdcc.fulfillment.v1.FulfillmentService/PrepareOrder`; exit code `0`; respuesta `READY`, correlación `cid-grpc-metadata`.
  - Salida de implementación/prueba: [`server.go`](../../src/fulfillment-service/internal/grpcserver/server.go), [`server_test.go`](../../src/fulfillment-service/internal/grpcserver/server_test.go).
- **S3 — requerido: sí — estado: `passed`**
  - Comandos: el `go test -v ./...` anterior y `docker compose exec -T postgres-primary psql -U admin -d fulfillment_db -tAc "SELECT order_number || '|' || status || '|' || correlation_id FROM fulfillments WHERE order_number='ORD-GRPC-E2E'"`; ambos exit code `0`.
  - Resultado observado: cobertura SQLite/repositorio pasada; PostgreSQL devolvió `ORD-GRPC-E2E|READY|cid-grpc-metadata`. El arranque creó `fulfillment_db` y ambas tablas requeridas.
  - Salidas: [`sql_test.go`](../../src/fulfillment-service/internal/repository/sql_test.go), [`02-init-schemas.sql`](../../docker/postgres/02-init-schemas.sql).
- **S4 — requerido: sí — estado: `passed`**
  - Comando: `go test -v ./...` en `src/fulfillment-service`; exit code `0`; pasaron los tests de consumidor, inbox idempotente y envelope/routing keys.
  - Comando de integración RabbitMQ: `curl --max-time 10 --fail-with-body --silent --user "$RABBITMQ_USER:$RABBITMQ_PASSWORD" --header 'content-type: application/json' --data-raw '{"properties":{"content_type":"application/json","delivery_mode":2,"correlation_id":"cid-compose-e2e"},"routing_key":"order.fulfillment.requested.v1","payload":"{\"eventId\":\"550e8400-e29b-41d4-a716-446655440020\",\"eventType\":\"order.fulfillment.requested\",\"eventVersion\":\"v1\",\"occurredAt\":\"2026-12-07T20:00:00Z\",\"correlationId\":\"cid-compose-e2e\",\"aggregateId\":\"ORD-COMPOSE-E2E\",\"producer\":\"order-service\",\"payload\":{\"orderNumber\":\"ORD-COMPOSE-E2E\",\"items\":[{\"productCode\":\"SKU-001\",\"quantity\":1}]}}","payload_encoding":"string"}' http://localhost:15672/api/exchanges/%2F/sdcc.orders.events/publish`; exit code `0`, respuesta `{"routed":true}`.
  - Resultado observado: fulfillment e inbox persistidos con `cid-compose-e2e`; el evento de salida elevó `orders.saga.events.queue` a `messages_ready=1`.
  - Salidas: [`consumer.go`](../../src/fulfillment-service/internal/messaging/consumer.go), [`publisher.go`](../../src/fulfillment-service/internal/messaging/publisher.go).
- **S5 — requerido: sí — estado: `passed`**
  - Comando: `CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" PACT_DO_NOT_TRACK=true go test ./...` (desde `src/fulfillment-service`); exit code `0`.
  - Resultado observado: Pact V4 verificó mensajes `completed` y `failed` (body y metadata); pasaron los contratos de entrada de Order y Payment.
  - Pact outputs: [`fulfillment-service-order-service.json`](../../tests/pacts/fulfillment-service-order-service.json), [`fulfillment-service-payment-service.json`](../../tests/pacts/fulfillment-service-payment-service.json), [`order-service-fulfillment-service.json`](../../tests/pacts/order-service-fulfillment-service.json).
- **S6 — requerido: sí — estado: `passed`**
  - Comandos: `docker compose config --quiet` (exit code `0`), `docker compose build fulfillment-service` (exit code `0`) y `docker compose up --build -d fulfillment-service` (exit code `0`).
  - Resultado observado: servicio `Up`, PostgreSQL y RabbitMQ `healthy`; log `fulfillment-service listening on :9090`.
  - Salidas: [`Dockerfile`](../../src/fulfillment-service/Dockerfile), [`compose.yaml`](../../compose.yaml).
- **S7 — requerido: sí — estado: `passed`**
  - Comando: `CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" PACT_DO_NOT_TRACK=true go test ./...` (desde `src/fulfillment-service`); exit code `0`.
  - Comandos de smoke gRPC: `go run github.com/fullstorydev/grpcurl/cmd/grpcurl@v1.9.3 -plaintext localhost:9090 list` y `go run github.com/fullstorydev/grpcurl/cmd/grpcurl@v1.9.3 -plaintext -d '{"orderNumber":"ORD-GRPC-E2E","correlationId":"cid-status-check"}' localhost:9090 sdcc.fulfillment.v1.FulfillmentService/GetPreparationStatus`; ambos exit code `0`. Reflection anunció Fulfillment/Health y la consulta devolvió el resultado persistido `READY`.
  - Salida documental: [`README.md`](../../src/fulfillment-service/README.md).

Nota de integración: el primer arranque encontró mounts bloqueados por SELinux y un usuario RabbitMQ ausente en las definiciones iniciales; se corrigieron los bind mounts (`:ro,z`) y se declararon el usuario/permisos, y el arranque limpio posterior pasó. Tras validar, se retiraron únicamente los dos registros/eventos de prueba y `docker compose down` terminó con exit code `0`; los volúmenes se conservaron. No se ejecutó CI.
