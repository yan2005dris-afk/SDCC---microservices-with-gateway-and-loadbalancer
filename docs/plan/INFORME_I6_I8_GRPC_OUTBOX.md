# Informe Técnico Local — Issues #25 (I6) y #27 (I8)

**Proyecto:** SDCC — Sistemas Distribuidos Orientados a Eventos (Java + Python + Go)  
**Issues cubiertas:**
- **#25 (`[I6]`):** Implementar servicio Go de preparación con gRPC y Pact V4 — PR [#37](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/pull/37) (rama `feat/i6-fulfillment-grpc-pact`, commit `a0c62f1`)
- **#27 (`[I8]`):** Despachar Outbox con *publisher confirms* y recuperación — PR [#38](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/pull/38) (rama `feat/i8-outbox-dispatcher`, commit `97baf1e`)

---

## 1. Alineación con el Reto Técnico Integrador

El reto exige evolucionar el sistema distribuido más allá de REST, combinando **REST + gRPC + RabbitMQ + Saga + Transactional Outbox** sobre una arquitectura políglota (**Java + Python + Go**) con propiedad estricta de datos (*Database-per-Service*).

| Requisito del Reto | Qué aportan #25 (I6) y #27 (I8) | Estado |
| :--- | :--- | :--- |
| **03 / 04.D — Servicio Go con negocio real y gRPC** | `src/fulfillment-service/` en Go con arquitectura hexagonal, contrato `.proto` unary (`PrepareOrder`, `GetPreparationStatus`), persistencia propia en `fulfillment_db` e idempotencia. | **Implementado (#25)** |
| **04.B — Mensajería RabbitMQ durable y confirmada** | `fulfillment-service` consume `orders.fulfillment.queue` con `ACK` post-persistencia y publica eventos con *publisher confirms*; `order-service` publica desde Outbox con mensajes `PERSISTENT` y `publisher-confirm-type: correlated`. | **Implementado (#25, #27)** |
| **04.C — Transactional Outbox + ventana at-least-once** | `OutboxDispatcher` en `order-service` (`#27`) + `fulfillment_outbox_events` en `fulfillment-service` (`#25`), recuperación automática al volver RabbitMQ y documentación de la ventana *publicar → confirmar → caída antes de marcar*. | **Implementado (#27, #25)** |
| **04.E — Contratos, pruebas y trazabilidad** | Propagación de `x-correlation-id` / `correlationId`, pruebas de contrato **Pact V4** en `tests/pacts/`, colección **Bruno gRPC** (`07`–`09`), comandos `grpcurl`/`grpcui` y Docker Compose. | **Implementado (#25, #27)** |
| **Pendiente de otras issues del equipo** | `payment-service` en Python (`#24`), cliente gRPC Java → Go en `order-service` (`#26`), endurecimiento completo de consumidores (`#28`), integración final (`#29`) y evidencias P01–P10 (`#30`). | **En curso / Abiertas** |

---

## 2. Cómo funciona gRPC y Protocol Buffers (y por qué lo usamos aquí)

### 2.1 ¿Qué es gRPC?
**gRPC** (*gRPC Remote Procedure Call*) es un framework de comunicación síncrona de alto rendimiento basado en **HTTP/2** y **Protocol Buffers (`.proto`)**:
1. **Contrato estricto (`.proto`):** los mensajes y métodos se definen una sola vez en `docs/api-contracts/proto/fulfillment.proto`. A partir de ese archivo se genera código fuertemente tipado tanto para el **servidor en Go** (`proto/v1/fulfillment.pb.go`, `fulfillment_grpc.pb.go`) como para el **cliente en Java** (`#26`).
2. **Serialización binaria:** a diferencia de JSON en REST, Protobuf serializa en formato binario compacto (menor tamaño de payload y menor latencia de parseo).
3. **Metadatos y Deadlines nativos:** sobre HTTP/2 se propagan cabeceras de trazabilidad (`x-correlation-id`) y *deadlines* (timeouts propagables) para evitar que un servicio lento bloquee al llamador.
4. **Server Reflection y Health Check:** nuestro servidor Go expone `grpc.reflection` y `grpc.health.v1.Health`, lo que permite inspeccionar y probar el servicio sin configuraciones extra usando `grpcurl`, `grpcui` o Bruno.

### 2.2 Diferencia entre REST, gRPC y RabbitMQ en nuestra arquitectura

| Protocolo | Tipo | Dónde se usa | Por qué se eligió |
| :--- | :--- | :--- | :--- |
| **REST (HTTP/JSON)** | Síncrono | `Gateway → order-service`, `order-service → inventory-service`, `order-service → payment-service` | Estándar para clientes externos (Gateway/Bruno) y APIs HTTP sencillas entre Java y Python. |
| **gRPC (HTTP/2 + Protobuf)** | Síncrono | `order-service (Java) → fulfillment-service (Go)` | Comunicación interna servicio-a-servicio con contrato binario fuertemente tipado (`.proto`), *deadlines* explícitos y soporte nativo de interoperabilidad Java ↔ Go. |
| **RabbitMQ (AMQP)** | Asíncrono | Exchange `sdcc.orders.events` (`topic`, durable) + colas por consumidor + DLQ (`orders.dlq`) | Desacopla productores y consumidores, absorbe caídas temporales (P02/P03/P08) y permite auditar/reaccionar a eventos de la Saga sin bloquear la petición HTTP. |

---

## 3. Issue #25 (`[I6]`): `fulfillment-service` en Go (gRPC + Hexagonal + Pact V4)

### 3.1 Arquitectura Hexagonal (`src/fulfillment-service/`)
El servicio se estructuró siguiendo el patrón hexagonal / vertical slice de `FlowTory/src/api-go`:

```text
src/fulfillment-service/
├── cmd/server/main.go                 # Wiring, arranque gRPC (:9090), Outbox dispatcher y consumidor AMQP
├── db/migrations/
│   └── 20261207000000_init_fulfillment.sql
├── internal/
│   ├── shared/platform/config.go      # Carga de variables de entorno, credenciales explícitas y TLS
│   └── fulfillment/
│       ├── domain/                    # Entidades, estados (PENDING/READY/FAILED) y validaciones de límites
│       ├── ports/                     # Interfaces Repository y EventPublisher
│       ├── app/                       # Casos de uso: PrepareOrder, GetPreparationStatus, ProcessEvent
│       └── adapters/
│           ├── postgres/              # Repositorio PostgreSQL + SQLite para tests (Inbox + Fulfillments + Outbox)
│           ├── grpc/                  # Servidor gRPC (PrepareOrder, GetPreparationStatus, Health, Reflection)
│           └── rabbitmq/              # Consumidor AMQP, publicador con publisher confirms y Pact V4 tests
├── proto/v1/                          # Stubs Go generados desde docs/api-contracts/proto/fulfillment.proto
└── Dockerfile                         # Build multi-stage (golang alpine → distroless nonroot)
```

### 3.2 Operaciones gRPC y cuándo usar cada una
Contrato canónico: `docs/api-contracts/proto/fulfillment.proto` (`sdcc.fulfillment.v1.FulfillmentService`):

1. **`PrepareOrder(PrepareOrderRequest) returns (PrepareOrderResponse)`**
   - Valida `order_number`, `items` y límites de entrada; extrae `x-correlation-id` de los metadatos gRPC (o del campo `correlation_id`).
   - **Idempotente por `order_number`:** si el pedido ya fue preparado, devuelve el mismo `fulfillment_id`, `status` y `updated_at` sin duplicar registros ni eventos.
   - **Fallo controlado:** si `simulate_outcome == "FAIL"`, persiste `PREPARATION_STATUS_FAILED` y emite `order.fulfillment.failed.v1` para disparar la compensación de la Saga.
   - **Éxito:** persiste `PREPARATION_STATUS_READY` y registra `order.fulfillment.completed.v1` en `fulfillment_outbox_events` dentro de la misma transacción local.

2. **`GetPreparationStatus(GetPreparationStatusRequest) returns (PrepareOrderResponse)`**
   - Consulta de solo lectura por `order_number` (devuelve `NotFound (5)` si el pedido no existe).
   - **Cuándo se usa:** para reconciliación tras un *timeout*/caída en `PrepareOrder` (escenario **P10**), permitiendo que `order-service` verifique si Go sí alcanzó a preparar el pedido antes de decidir si compensar o reintentar.

### 3.3 Persistencia propia (`fulfillment_db`)
- `fulfillments`: estado de preparación por `order_number` (`UNIQUE`).
- `fulfillment_inbox_events`: registro `UNIQUE (event_id)` para descartar mensajes duplicados de RabbitMQ.
- `fulfillment_outbox_events`: eventos pendientes de publicación hacia `sdcc.orders.events` con *publisher confirms*.

### 3.4 Pact V4 Consumer-Driven Contract Tests (`tests/pacts/`)
Para validar que los eventos entre microservicios cumplan el contrato sin necesidad de levantar todo el ecosistema en cada test, se integró **`pact-go/v2` (Pact V4 Message)**:
- `tests/pacts/fulfillment-service-order-service.json`: contrato de `fulfillment-service` consumiendo `order.fulfillment.requested.v1`.
- `tests/pacts/fulfillment-service-payment-service.json`: contrato de `fulfillment-service` consumiendo `order.payment.authorized.v1`.
- `tests/pacts/order-service-fulfillment-service.json`: verificación de `fulfillment-service` como productor de `order.fulfillment.completed.v1` y `order.fulfillment.failed.v1`.

### 3.5 Evidencia de pruebas realizadas (#25)
- `go test -v ./...` (dominio, SQLite/PostgreSQL, gRPC, RabbitMQ y Pact V4): **PASS**.
- `go build ./...`: **PASS**.
- Pruebas en vivo sobre Docker Compose (`postgres-primary`, `rabbitmq`, `fulfillment-service:9090`) con `grpcurl` y `grpcui`:
  - `PrepareOrder` (`ORD-BRUNO-001`, `ORD-BRUNO-002`, `ORD-DEMO-001`): `PREPARATION_STATUS_READY`.
  - Reintento idempotente (`ORD-BRUNO-001`): mismo `fulfillment_id` sin duplicar fila en `fulfillment_db`.
  - Fallo controlado (`ORD-BRUNO-FAIL-001`, `simulate_outcome: "FAIL"`): `PREPARATION_STATUS_FAILED`.
  - `GetPreparationStatus`: `NotFound (5)` para inexistentes y `PREPARATION_STATUS_READY` para existentes.
- Colección Bruno gRPC añadida en `tests/bruno/collection/07-fulfillment-prepare.bru`, `08-fulfillment-prepare-fail.bru` y `09-fulfillment-status.bru`.

---

## 4. Issue #27 (`[I8]`): Transactional Outbox Dispatcher en `order-service` (Java)

### 4.1 Problema que resuelve (Escenario P08)
Si `order-service` guarda un cambio de estado en PostgreSQL y luego intenta publicar directamente a RabbitMQ, una caída del broker provocaría pérdida del evento (inconsistencia entre BD y mensajería).

### 4.2 Implementación en `src/order-service/`
- **Dependencia y configuración:** `spring-boot-starter-amqp` en `pom.xml`, `spring.rabbitmq.publisher-confirm-type: correlated`, `spring.rabbitmq.publisher-returns: true` y propiedades `sdcc.outbox.*` en `application.yml` y `compose.yaml`.
- **`RabbitOutboxPublisher`** (`com.distribuidos.order.outbox`):
  - Construye el envelope JSON estándar (`eventId`, `eventType`, `eventVersion`, `occurredAt`, `correlationId`, `aggregateId`, `producer: "order-service"`, `payload`).
  - Publica con `MessageDeliveryMode.PERSISTENT` y `mandatory = true` hacia el exchange `sdcc.orders.events`.
  - Espera el *publisher confirm* (`CorrelationData.getFuture().get(timeout)`). Si recibe `NACK`, un mensaje *returned* (sin ruta) o *timeout*, lanza `OutboxPublishException`.
- **`OutboxDispatcher`** (`@Scheduled`):
  - Consulta lotes de eventos `PENDING` en `outbox_events` (en `PRIMARY`).
  - Marca `PUBLISHED` y `published_at` **únicamente** después de recibir confirmación `ACK` del broker.
  - Si RabbitMQ está caído o devuelve error, incrementa `retry_count`, deja el evento en `PENDING` y lo vuelve a intentar automáticamente en el siguiente ciclo cuando el broker regresa.

### 4.3 Ventana `publicar → confirmar → caída antes de marcar` (At-Least-Once)
Documentada en `docs/architecture/RABBITMQ_TOPOLOGY.md`:
- Si `order-service` publica el mensaje, RabbitMQ lo confirma (`ACK`), pero `order-service` cae justo antes de ejecutar el `UPDATE outbox_events SET status = 'PUBLISHED'`, al reiniciarse el dispatcher volverá a publicar el mismo evento con el **mismo `eventId`**.
- Por eso el Outbox garantiza entrega **at-least-once** (al menos una vez), no *exactly-once*. La protección final recae en la tabla de **Inbox idempotente** de cada consumidor (`UNIQUE (event_id)`), que detecta el duplicado y lo descarta con `ACK` sin repetir efectos de negocio.

### 4.4 Evidencia de pruebas realizadas (#27)
- `mvn spotless:check` (104 archivos): **PASS**.
- `mvn test` en `src/order-service` (106 tests, 0 fallos — incluye `RabbitOutboxPublisherTest` y `OutboxDispatcherTest` cubriendo ACK, NACK, timeout, broker caído, recuperación automática y estabilidad de `eventId`): **PASS**.
- `docker compose config --quiet`: **PASS**.

---

## 5. Comandos rápidos de reproducción

```bash
# 1. Levantar Postgres, RabbitMQ y fulfillment-service
docker compose up -d --build postgres-primary rabbitmq fulfillment-service

# 2. Ejecutar tests Go + Pact V4 (desde la raíz del repo)
cd src/fulfillment-service && CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib" go test -v ./...

# 3. Abrir UI web interactiva para probar gRPC (grpcui)
docker run --rm --network host fullstorydev/grpcui -plaintext localhost:9090
```
