# fulfillment-service

Servicio Go que prepara pedidos por gRPC, persiste resultados en PostgreSQL y procesa/publica eventos RabbitMQ siguiendo `docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md`.

## Desarrollo y contratos

Desde la raíz del repositorio, instala primero la biblioteca nativa Pact requerida por `pact-go` (Linux requiere cgo y `gcc`):

```bash
cd src/fulfillment-service
go run github.com/pact-foundation/pact-go/v2@v2.9.1 install --libDir "$PWD/.pact/lib"
export CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib"
export LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
go test -v ./...
go build ./...
```

Los tests Pact V4 generan los contratos JSON en `tests/pacts/` y verifican los mensajes consumidos y producidos.

El código sigue una estructura hexagonal en `internal/fulfillment`: `domain` contiene entidades y validación, `ports` define las interfaces, `app` orquesta los casos de uso y `adapters` integra PostgreSQL, gRPC y RabbitMQ. La configuración compartida está en `internal/shared/platform/` y el esquema relacional en `db/migrations/`.

En ejecución se debe configurar `DATABASE_URL` o `DB_PASSWORD`, y `RABBITMQ_URL` o `RABBITMQ_PASSWORD`; no hay contraseñas de fallback en el servicio. PostgreSQL usa `sslmode=require` por defecto. Compose desactiva TLS únicamente para la red local del stack (`DB_SSLMODE=disable`). Las solicitudes aceptan como máximo 100 items y 1 MiB por mensaje RabbitMQ; eventos procesados y resultados por publicar se registran transaccionalmente en inbox/outbox.

## gRPC

Con el stack iniciado (`docker compose up --build`), el servidor escucha en `localhost:9090`, anuncia reflection y health check. Para inspeccionarlo con `grpcurl`:

```bash
grpcurl -plaintext localhost:9090 list
grpcurl -plaintext localhost:9090 sdcc.fulfillment.v1.FulfillmentService/GetPreparationStatus \
  -d '{"order_number":"ORD-abc123","correlation_id":"cid-12345"}'
```

`PrepareOrder` recibe `order_number`, al menos un item con `product_code` y `quantity > 0`, `correlation_id` y `simulate_outcome` opcional (`FAIL` simula un resultado fallido). También propaga el metadata gRPC `x-correlation-id`, que tiene precedencia sobre el campo del request.

## Regenerar stubs Protobuf

Requiere Docker. Desde cualquier directorio del repositorio:

```bash
./src/fulfillment-service/generate-proto.sh
```

El script genera stubs Go desde `docs/api-contracts/proto/fulfillment.proto` usando `namely/protoc-all:1.51_0`.