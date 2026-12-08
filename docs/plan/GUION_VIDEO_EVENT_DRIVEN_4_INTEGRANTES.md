# Guion Detallado del Video (4 Integrantes) y Guía Técnica de Funcionamiento

**Reto:** Aplicaciones Distribuidas — *Más allá de REST: sistemas distribuidos orientados a eventos*  
**Duración objetivo:** **7:30 minutos** *(límite estricto: 5 a 8 minutos)*  
**Formato:** Demostración técnica en vivo sobre Docker Compose con participación hablada e identificada de los **4 integrantes**.

---

## Parte 1 — Cómo funciona cada componente del sistema (referencia para explicar en el video)

### 1. Arquitectura general y propiedad de datos (*Database-per-Service*)
- **Spring Cloud Gateway + Eureka:** punto único de entrada HTTP (`:8080`) y descubrimiento de servicios Java (`order-service`, `inventory-service`). Los servicios políglotas (`payment-service` en Python y `fulfillment-service` en Go) se resuelven mediante el **DNS interno de Docker Compose** (`payment-service:8084`, `fulfillment-service:9090`), sin IPs fijas.
- **Propiedad estricta de datos:** ningún servicio escribe ni lee tablas privadas de otro:
  - `order-service` (Java) → `orders_db` (`orders`, `order_items`, `order_sagas`, `outbox_events`, `inbox_processed_events`)
  - `inventory-service` (Java) → `inventory_db` (`inventory_products`, `stock_movement_history`)
  - `payment-service` (Python) → `payments_db` (`payments`, `payment_inbox_events`)
  - `fulfillment-service` (Go) → `fulfillment_db` (`fulfillments`, `fulfillment_inbox_events`, `fulfillment_outbox_events`)

### 2. Por qué combinamos REST, gRPC y RabbitMQ
- **REST (HTTP/JSON, síncrono):** usado en el borde (`Cliente → Gateway → order-service`) y en operaciones de consulta/reserva/cobro (`order-service → inventory-service` y `order-service → payment-service`).
- **gRPC (HTTP/2 + Protocol Buffers, síncrono):** usado en `order-service (Java) → fulfillment-service (Go)` mediante el contrato canónico `docs/api-contracts/proto/fulfillment.proto`. Aporta tipado estricto multi-lenguaje, serialización binaria compacta, propagación de metadatos (`x-correlation-id`) y *deadlines* explícitos.
- **RabbitMQ (AMQP, asíncrono):** exchange durable `sdcc.orders.events` (`topic`), colas durables por consumidor (`orders.payment.queue`, `orders.fulfillment.queue`, `orders.saga.events.queue`, `orders.audit.queue`) y Dead Letter Exchange/Queue (`sdcc.orders.dlx` → `orders.dlq`). Desacopla productores y consumidores y absorbe caídas temporales.

### 3. Cómo funciona gRPC en `fulfillment-service` (Go, arquitectura hexagonal)
- **Estructura (`src/fulfillment-service/`):** sigue arquitectura hexagonal (`cmd/server`, `db/migrations`, `internal/shared/platform`, `internal/fulfillment/{domain,ports,app,adapters/{postgres,grpc,rabbitmq}}`, `proto/v1`).
- **`PrepareOrder` (unary):** recibe `order_number`, `correlation_id` e `items`. Es **idempotente por `order_number`** (si llega repetido devuelve el mismo `fulfillment_id` sin duplicar efecto). Soporta `simulate_outcome="FAIL"` para pruebas controladas de compensación. Persiste el estado y el evento de salida (`order.fulfillment.completed.v1` / `order.fulfillment.failed.v1`) en la misma transacción local.
- **`GetPreparationStatus` (unary):** consulta de solo lectura por `order_number` (devuelve `NotFound (5)` si no existe). Se usa para reconciliar estado tras un *timeout* o caída de Go (escenario **P10**).
- **Pact V4 (`tests/pacts/`):** valida los contratos de eventos entre `fulfillment-service`, `order-service` y `payment-service` sin levantar todo el stack.

### 4. Cómo funciona la Saga orquestada y su compensación
- `order-service` orquesta el proceso en `order_sagas`:
  `STARTED → INVENTORY_RESERVED → PAYMENT_PENDING → PAYMENT_AUTHORIZED → FULFILLMENT_PENDING → COMPLETED (CONFIRMED)`.
- Si falla el pago (`REJECTED` / timeout) o la preparación (`FAILED` / gRPC error), la Saga pasa a **`COMPENSATING`**, ejecuta `POST /api/inventory/release` (compensación real e idempotente que devuelve el stock en `inventory_db`), emite `order.compensated.v1` y cierra en **`COMPENSATED` (`CANCELLED`)**.

### 5. Cómo funciona Transactional Outbox + Publisher Confirms + Inbox Idempotente
- **Atomicidad local:** `order-service` guarda la mutación de `orders`/`order_sagas` y el evento `PENDING` en `outbox_events` dentro de la **misma transacción** en `PRIMARY`.
- **Despacho confirmado (`OutboxDispatcher` + `RabbitOutboxPublisher`):** lee eventos `PENDING`, los publica como mensajes `PERSISTENT` con `mandatory=true` y espera el *publisher confirm* (`publisher-confirm-type: correlated`). Solo marca `PUBLISHED` tras recibir `ACK`. Si RabbitMQ está caído, incrementa `retry_count`, conserva `PENDING` y despacha automáticamente cuando vuelve el broker (**P08**).
- **Ventana *at-least-once* y deduplicación:** si el servicio publica, RabbitMQ confirma (`ACK`) y el servicio cae justo antes de marcar `PUBLISHED`, al reiniciar reenviará el mismo evento con el **mismo `eventId`**. Cada consumidor registra `eventId` con restricción `UNIQUE` en su tabla Inbox dentro de la misma transacción: si ya existe, lo descarta con `ACK` sin duplicar efectos (**P04**).

---

## Parte 2 — Guion Detallado Minuto a Minuto (4 Integrantes · 7:30 min)

> **Regla obligatoria:** cada integrante se presenta con su nombre al iniciar su tramo y muestra evidencia real en ejecución.

### Tramo 1 — Integrante 1 (`0:00 – 1:45`) · Arquitectura, Dominio y Flujo Exitoso (P01)
- **En pantalla:** diagrama de arquitectura + `docker compose ps` + Eureka (`:8761`) + Bruno/terminal creando pedido + logs con `correlationId`.
- **Qué dice:**
  1. *"Hola, soy [Nombre 1]. Somos el equipo [X] y presentamos la evolución de nuestra plataforma de pedidos hacia una arquitectura orientada a eventos en Java, Python y Go."*
  2. Explica brevemente las 4 responsabilidades (`order-service`, `inventory-service`, `payment-service`, `fulfillment-service`), la propiedad de datos (*Database-per-Service*) y por qué se combina REST, gRPC y RabbitMQ.
  3. **Demo P01:** envía `POST /api/orders` por el Gateway (`:8080`) con cabecera `X-Correlation-Id`. Muestra la respuesta `201 Created`, consulta `GET /api/orders/{orderNumber}/saga` confirmando estado `COMPLETED` (`CONFIRMED`) y señala el mismo `correlationId` en los logs.

### Tramo 2 — Integrante 2 (`1:45 – 3:30`) · Python (`payment-service`), RabbitMQ y Compensación Saga (P07, P02–P03)
- **En pantalla:** RabbitMQ Management UI (`http://localhost:15672` — exchange `sdcc.orders.events`, colas durables y `orders.dlq`) + terminal con Bruno/curl + consulta de stock en `inventory-service`.
- **Qué dice:**
  1. *"Hola, soy [Nombre 2] y estuve a cargo de [responsabilidad: Python / RabbitMQ / Saga]."*
  2. Muestra la topología RabbitMQ: exchange `topic` durable, colas por consumidor y `orders.dlq`.
  3. **Demo P07 (Compensación):** muestra stock inicial, crea un pedido con `simulateOutcome: "REJECT"` en pago, muestra cómo `order-service` transiciona a `COMPENSATING → COMPENSATED` (`CANCELLED`) y comprueba en `inventory-service` que el stock fue **liberado realmente**.
  4. **Demo P02–P03 (breve):** muestra que al detener un consumidor los mensajes se acumulan en su cola durable y al reiniciarlo se procesan hasta converger.

### Tramo 3 — Integrante 3 (`3:30 – 5:30`) · Go (`fulfillment-service`), gRPC, Hexagonal y Pact V4 (P09, P10)
- **En pantalla:** `docs/api-contracts/proto/fulfillment.proto` + árbol `src/fulfillment-service/` + `grpcui` o `grpcurl` + salida de `go test -v ./...` (Pact V4) + caída/recuperación de `fulfillment-service`.
- **Qué dice:**
  1. *"Hola, soy [Nombre 3] y desarrollé `fulfillment-service` en Go con gRPC, arquitectura hexagonal y pruebas de contrato Pact V4."*
  2. Explica `fulfillment.proto` (`PrepareOrder` idempotente + `GetPreparationStatus` para reconciliación) y la ventaja de gRPC (HTTP/2, binario, *deadlines*, Reflection/Health) frente a REST.
  3. **Demo P09:** muestra la llamada gRPC real (`PrepareOrder` → `PREPARATION_STATUS_READY`, reintento idempotente con el mismo `fulfillment_id`, y `GetPreparationStatus`) + verificación en `fulfillment_db` + paso rápido por `go test -v ./...` mostrando los contratos Pact V4 en `tests/pacts/`.
  4. **Demo P10:** detiene `fulfillment-service` (`docker compose stop fulfillment-service`), provoca la llamada gRPC mostrando el error/*deadline* manejado sin devolver éxito falso, reinicia el contenedor y demuestra la recuperación.

### Tramo 4 — Integrante 4 (`5:30 – 7:30`) · Transactional Outbox, Idempotencia/DLQ y Cierre (P08, P04/P06)
- **En pantalla:** terminal deteniendo RabbitMQ + consulta SQL a `outbox_events` (`PENDING` → `PUBLISHED`) + `orders.dlq` en RabbitMQ UI + resumen final.
- **Qué dice:**
  1. *"Hola, soy [Nombre 4] y trabajé en Transactional Outbox, idempotencia, DLQ e integración."*
  2. **Demo P08 (Outbox):** detiene `rabbitmq` (`docker compose stop rabbitmq`), crea una transición en `order-service` y muestra en PostgreSQL que el pedido y el registro en `outbox_events` quedaron en `PENDING`. Reinicia `rabbitmq` y muestra cómo `OutboxDispatcher` despacha automáticamente el evento con *publisher confirm* y lo marca `PUBLISHED`.
  3. Explica en 20 segundos la ventana **publicar → confirmar → caída antes de marcar** (*at-least-once*) y cómo la tabla Inbox (`UNIQUE event_id`) evita efectos duplicados (**P04**). Muestra brevemente un mensaje inválido enviado a `orders.dlq` sin bloquear la cola (**P06**).
  4. **Cierre (7:00 – 7:30):** resume los principales retos resueltos (interoperabilidad Java/Python/Go, consistencia eventual, recuperación ante fallos), menciona limitaciones honestas y recuerda que las evidencias completas P01–P10, scripts y colección Bruno están en el repositorio de GitHub.

---

## Parte 3 — Comandos rápidos para tener abiertos antes de grabar

```bash
# Levantar infraestructura y servicios
docker compose up -d --build

# Ver estado de contenedores
docker compose ps

# UI web para gRPC (fulfillment-service)
docker run --rm --network host fullstorydev/grpcui -plaintext localhost:9090

# Pruebas unitarias + Pact V4 en Go
cd src/fulfillment-service && CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib" go test -v ./...

# Consultar Outbox en orders_db (P08)
docker exec postgres-primary psql -U admin -d orders_db -c "SELECT event_id, event_type, status, retry_count, published_at FROM outbox_events ORDER BY created_at DESC LIMIT 5;"

# Consultar fulfillments en fulfillment_db (P09)
docker exec postgres-primary psql -U admin -d fulfillment_db -c "SELECT fulfillment_id, order_number, status, correlation_id FROM fulfillments ORDER BY created_at DESC LIMIT 5;"
```
