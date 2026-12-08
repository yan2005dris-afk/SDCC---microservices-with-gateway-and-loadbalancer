# Plan PDD: Reestructuración hexagonal de `fulfillment-service` (estilo `FlowTory/src/api-go`)

Status: done

## Objetivo
Reestructurar `src/fulfillment-service` siguiendo la arquitectura hexagonal / vertical slice de `../FlowTory/src/api-go`, manteniendo `src/api-gateway` en Java y preservando el 100% de la funcionalidad, contratos gRPC/RabbitMQ y pruebas Pact V4.

## Estructura Objetivo
```text
src/fulfillment-service/
├── cmd/
│   └── server/
│       └── main.go
├── db/
│   └── migrations/
│       └── 20261207000000_init_fulfillment.sql
├── internal/
│   ├── shared/
│   │   └── platform/
│   │       └── config.go
│   └── fulfillment/
│       ├── domain/
│       │   ├── fulfillment.go
│       │   └── fulfillment_test.go
│       ├── ports/
│       │   └── ports.go          # Repository, EventPublisher
│       ├── app/
│       │   ├── service.go        # Casos de uso PrepareOrder / GetPreparationStatus / ProcessEvent
│       │   └── service_test.go
│       └── adapters/
│           ├── postgres/
│           │   ├── sql.go
│           │   └── sql_test.go
│           ├── grpc/
│           │   ├── server.go
│           │   └── server_test.go
│           └── rabbitmq/
│               ├── envelope.go
│               ├── publisher.go
│               ├── consumer.go
│               ├── consumer_test.go
│               ├── pact_helpers_test.go
│               ├── pact_consumer_test.go
│               └── pact_provider_test.go
├── proto/
│   └── v1/
│       ├── fulfillment.pb.go
│       └── fulfillment_grpc.pb.go
├── Dockerfile
├── generate-proto.sh
├── go.mod
├── go.sum
└── README.md
```

## Pasos
1. **Limpieza de artefactos residuales**: eliminar `src/fulfillment-service/github.com/` y `src/fulfillment-service/proto/v1/docs/` (y ajustar `generate-proto.sh` si es necesario).
2. **Migraciones (`db/migrations/`)**: añadir `db/migrations/20261207000000_init_fulfillment.sql` alineado con `docker/postgres/02-init-schemas.sql`.
3. **Configuración compartida (`internal/shared/platform/`)**: extraer la carga de configuración (`config.go`) desde `cmd/server/main.go`.
4. **Módulo hexagonal (`internal/fulfillment/`)**:
   - `domain/`: entidades y reglas de negocio puras.
   - `ports/`: interfaces `Repository` y `EventPublisher`.
   - `app/`: servicio de aplicación que orquesta preparación idempotente y publicación de eventos.
   - `adapters/postgres/`, `adapters/grpc/`, `adapters/rabbitmq/`: mover y adaptar los adaptadores y sus tests (incluidos los Pact V4 tests).
5. **Wiring (`cmd/server/main.go`) y docs**: actualizar imports en `main.go`, `Dockerfile` (si aplica) y `README.md`.
6. **Verificación**: ejecutar `go test -v ./...` y `go build ./...` en `src/fulfillment-service/`, verificando que todos los tests unitarios y Pact V4 pasen sin regresiones.

## Especificaciones verificables
- **S1**: estructura hexagonal objetivo presente; directorios residuales `github.com/` y `proto/v1/docs/` ausentes.
- **S2**: migración PostgreSQL de fulfillment coincide con las definiciones de tablas del esquema de inicialización Docker.
- **S3**: configuración requiere credenciales explícitas y usa TLS PostgreSQL por defecto; Compose solo desactiva TLS para su red local.
- **S4**: validación de entradas acotada; procesamiento Inbox/fulfillment/Outbox transaccional e idempotente; resultados se publican con confirmación y reintento.
- **S5**: contratos v1 gRPC/RabbitMQ y Pact V4 existentes se conservan; los mensajes Pact sin items válidos registran Inbox sin crear una preparación.
- **S6**: wiring y configuración Compose siguen siendo válidos y la documentación refleja el Outbox local de fulfillment.
- **S7**: gates obligatorios `go test -v ./...` y `go build ./...` pasan.

## 8. Verificación

| Spec IDs | Requerido | Estado | Comando / job exacto | Código / resultado | Salida observada | Enlace de salida |
|---|---|---|---|---|---|---|
| S2, S4, S5, S7 | Sí | passed | `CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" go test -v ./...` (cwd `src/fulfillment-service`) | exit code 0 | Todos los paquetes pasan: gRPC, PostgreSQL/SQLite (incluidos paridad de migración y rollback transaccional), consumidor/publicador RabbitMQ, Pact V4 consumer/provider, app, dominio y configuración. La primera corrida completa falló porque la validación rechazaba mensajes Pact sin items; se corrigió para registrar Inbox sin crear fulfillment y esta corrida final pasó. | No disponible: salida local de terminal, sin URL persistida |
| S4, S5 | Sí | passed | `CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" go test ./internal/fulfillment/adapters/rabbitmq -run 'Test(Consumer|Publisher)' -count=1` (cwd `src/fulfillment-service`) | exit code 0 | Pruebas focalizadas de deduplicación, eventos sin items según Pact, límites de cuerpo, confirmaciones, mensajes unroutable y ausencia de ACK obsoleto pasan. | No disponible: salida local de terminal, sin URL persistida |
| S7 | Sí | passed | `go build ./...` (cwd `src/fulfillment-service`) | exit code 0 | Build completado sin salida de error. | No disponible: salida local de terminal, sin URL persistida |
| S1 | Sí | passed | `test ! -e github.com && test ! -e proto/v1/docs && test -d cmd/server && test -f db/migrations/20261207000000_init_fulfillment.sql && test -d internal/shared/platform && test -d internal/fulfillment/domain && test -d internal/fulfillment/ports && test -d internal/fulfillment/app && test -d internal/fulfillment/adapters/postgres && test -d internal/fulfillment/adapters/grpc && test -d internal/fulfillment/adapters/rabbitmq && test -d proto/v1 && test -d ../../tests/pacts` (cwd `src/fulfillment-service`) | exit code 0 | Estructura objetivo presente; ambos directorios residuales ausentes; `tests/pacts/` disponible. | No disponible: salida local de terminal, sin URL persistida |
| S3, S6 | Sí | passed | `docker compose -f ../../compose.yaml config --quiet` (cwd `src/fulfillment-service`) | exit code 0 | Compose valida sin errores; la configuración local especifica `DB_SSLMODE=disable`. | No disponible: salida local de terminal, sin URL persistida |
| S5 | Sí | inconclusive | `git ls-tree -r --name-only HEAD -- tests/pacts` (cwd `src/fulfillment-service`) | exit code 0; salida vacía | No hay contratos Pact previos versionados en `HEAD`; no se puede comparar compatibilidad before/after. Las Pact actuales pasan en el test completo, pero la compatibilidad histórica queda sin evidencia. | No disponible: salida local de terminal, sin URL persistida |
| S6 | No | not_run | `docker compose -f ../../compose.yaml up` (cwd `src/fulfillment-service`; no ejecutado) | omitido | No se inició el stack; la verificación requerida para este plan es tests/build, y Compose se validó sin iniciar servicios. | No aplica |

## Hallazgos de revisión y límites
- El texto `{{reviewer_feedback}}` no se expandió en la solicitud y no existe un artefacto local con el dictamen; las correcciones se limitaron a los problemas de fiabilidad/validación cubiertos por pruebas y gates de este servicio.
- El hallazgo de que el consumidor no tiene DLQ no se confirma: `orders.fulfillment.queue` declara `x-dead-letter-exchange=sdcc.orders.dlx` y `orders.dlq` está enlazada con routing key `#` en `docker/rabbitmq/definitions.json`; el `Nack(false, false)` existente se conserva y enruta los rechazos a esa DLQ.
