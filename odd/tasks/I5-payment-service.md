# ODD — I5: Servicio Python de pagos (REST + RabbitMQ)

**Objetivo:** agregar `payment-service` (Python) con persistencia propia, endpoint REST invocado por `order-service` y participación en RabbitMQ según el contrato aprobado en I1.
**Rama propuesta:** `feature/i5-payment-service`
**Estrategia de entrega:** `ask-on-risk` (commits por work unit; PR al final)
**Test runner:** `pytest` (Python) + `mvn -f src/pom.xml verify -pl order-service` (Java)
**Documento padre (diseño aprobado):** `docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md` (#20), `docs/architecture/RABBITMQ_TOPOLOGY.md` (#21)
**Depende de:** #20 (contratos), #21 (topología RabbitMQ) — ambos ya en `develop`.
**Paralelo con:** #22/#23/#25/#27 (ya en `develop`; #25 fulfillment y #27 outbox dispatcher incluidos).

> **Clasificación (skill 01-qa-review): ODD.** El contrato REST, la máquina de estados de la Saga, las tablas (`payments`, `payment_inbox_events`) y la topología de colas ya están aprobados en #20/#21. #24 no introduce decisiones de arquitectura nuevas: implementa la porción Python + el adaptador REST Java contra ese contrato. Si se cambiara el contrato, sería SDD.

---

## Gap Analysis (evidencia con codegraph)

Lo que **ya existe** y no hay que rehacer:

- Contrato REST `POST /api/payments` y `GET /api/payments/{orderNumber}`: `SAGA_DOMAIN_AND_CONTRACTS.md §5.1`.
- Topología `orders.payment.queue` con bindings a `order.inventory.reserved.v1`, `order.payment.requested.v1`, `order.compensation.requested.v1`: `docker/rabbitmq/definitions.json`.
- Outbox/Inbox y persistencia de Saga: `order-service` (`SagaPersistenceService`, `OutboxEvent`, `InboxProcessedEvent`) — #22.
- Orquestación y compensación: `OrderSagaOrchestrator` ya llama `paymentStepClient.authorize(...)` y compensa ante rechazo/error — #23.
- `ApiExceptionHandler` ya traduce `SagaStepRejectedException` → `422`.

Lo que **falta** para #24:

| # | Gap | Evidencia |
|---|-----|-----------|
| G1 | No existe `payment-service` (ni código Python, ni Dockerfile, ni tests). | `src/` solo contiene `api-gateway`, `eureka-server`, `inventory-service`, `order-service`; `git ls-files` no tiene `.py`. |
| G2 | No existe `payments_db` ni las tablas `payments` / `payment_inbox_events`. | `docker/postgres/02-init-schemas.sql` crea solo `orders_db` e `inventory_db`. |
| G3 | `compose.yaml` no define `payment-service`; `.env.example` no tiene variables de pago. | `grep payment compose.yaml` → sin resultados. |
| G4 | El cliente Java de pagos es un **stub** que siempre autoriza. | `DefaultPaymentStepClient.authorize()` devuelve `new PaymentResult("pay-"+orderNumber, "AUTHORIZED")`. |
| G5 | No hay adaptador REST real ni timeouts/errores para pagos. | `SagaClientsConfig` registra el stub con `@ConditionalOnMissingBean`; no existe `RestPaymentStepClient`. |
| G6 | **`order-service` no publica el Outbox a RabbitMQ.** | No hay `spring-boot-starter-amqp`, `RabbitTemplate` ni `@RabbitListener` en `src/`. El Outbox se persiste pero nunca se publica. |
| G7 | No hay consumidor Java de `order.payment.authorized.v1` / `order.payment.rejected.v1`. | Idem G6. Hoy la Saga avanza solo por la respuesta REST síncrona. |
| G8 | El presupuesto de tiempo del Gateway (3 s) no contempla inventario + pago + fulfillment. | `src/api-gateway/src/main/resources/application.yml` → `resilience4j.timelimiter.default.timeout-duration: 3s`. |

**Consecuencia de G6/G7:** sin un publicador de Outbox, el consumidor RabbitMQ de Python no recibe eventos reales de `order-service`. `OutboxEventRepository` ya expone `findTop50ByStatusOrderByCreatedAtAsc` y `OutboxStatus.PENDING` existe en `OutboxEvent`: el diseño esperaba un publisher que nunca se implementó.

**Decisión de alcance (L2, autorizada por el usuario):** G6 y G7 se incorporan a #24 como **Tasks G y H** (specs S13 y S14), en lugar de dejarse como follow-up:

- **G6 → Task G (S13):** `OutboxPublisher` programado que lee `PENDING`, publica a `sdcc.orders.events` con `routingKey` persistido y marca `PUBLISHED`/incrementa `retryCount`. Es de bajo riesgo: puro efecto lateral, no toca las transiciones de la Saga.
- **G7 → Task H (S14):** consumidor Java idempotente de `order.payment.authorized.v1`/`order.payment.rejected.v1` desde `orders.saga.events.queue`, con dedupe por `eventId` (`InboxProcessedEvent`) y **restricción de diseño**: la transición de la Saga sigue siendo autoridad del orquestador síncrono REST; el consumidor solo registra/loguea y, como mucho, dispara compensación si la Saga aún está en estado de pago pendiente (guard por `SagaStatus`). Nunca re-dirige una Saga ya avanzada.

Queda fuera del alcance de #24: `fulfillment-service` (#25) y la integración gRPC (#26).

---

## Specs

### S1 — Servicio Python en Compose
- Directorio `src/payment-service/` con app FastAPI (recomendado; alternativa Flask descartada por validación Pydantic + OpenAPI), `requirements.txt`, `Dockerfile`.
- Servicio `payment-service` en `compose.yaml`, puerto `8084`, red `sdcc-network`.
- `depends_on`: `postgres-primary` (healthy) y `rabbitmq` (healthy).
- `healthcheck`: `GET /health` responde `200`.
- Variables: `PAYMENT_DB_URL`, `RABBITMQ_HOST/PORT/USER/PASSWORD/VHOST`, `PAYMENT_FORCE_OUTCOME`, `PORT`.

### S2 — Persistencia propia (`payments_db`)
- `CREATE DATABASE payments_db` idempotente (init SQL + creación tolerante al arranque).
- Tabla `payments`:
  - `payment_id VARCHAR(64) PRIMARY KEY`
  - `order_number VARCHAR(64) UNIQUE NOT NULL`
  - `amount NUMERIC(12,2) NOT NULL`
  - `currency VARCHAR(3) NOT NULL DEFAULT 'USD'`
  - `status VARCHAR(24) NOT NULL` (`AUTHORIZED` | `REJECTED` | `VOIDED` | `REFUNDED`)
  - `reason VARCHAR(64) NULL`
  - `correlation_id VARCHAR(128) NOT NULL`
  - `processed_at TIMESTAMPTZ NOT NULL`
  - `created_at`/`updated_at TIMESTAMPTZ`
- Tabla `payment_inbox_events`:
  - `event_id VARCHAR(64) UNIQUE NOT NULL`
  - `event_type VARCHAR(100) NOT NULL`
  - `correlation_id VARCHAR(128) NOT NULL`
  - `processed_at TIMESTAMPTZ NOT NULL`

### S3 — REST `POST /api/payments` (Autorizar/Rechazar)
Cabeceras: `Content-Type: application/json`, `X-Correlation-Id`, `Idempotency-Key: <orderNumber>`.
Request (contrato exacto):
```json
{
  "orderNumber": "ORD-abc123",
  "customerEmail": "juan@example.invalid",
  "amount": 3799.98,
  "currency": "USD",
  "simulateOutcome": "AUTHORIZE"
}
```
`simulateOutcome` opcional: `AUTHORIZE` | `REJECT` (precedencia: body > `PAYMENT_FORCE_OUTCOME` > `AUTHORIZE`).

Response `200 OK`:
```json
{
  "paymentId": "pay-9f8e7d6c",
  "orderNumber": "ORD-abc123",
  "amount": 3799.98,
  "status": "AUTHORIZED",
  "correlationId": "cid-12345",
  "processedAt": "2026-12-07T20:00:00Z"
}
```
Response `402 Payment Required` / `422 Unprocessable Entity`:
```json
{
  "paymentId": "pay-9f8e7d6c",
  "orderNumber": "ORD-abc123",
  "status": "REJECTED",
  "reason": "INSUFFICIENT_FUNDS",
  "correlationId": "cid-12345",
  "processedAt": "2026-12-07T20:00:00Z"
}
```

### S4 — REST `GET /api/payments/{orderNumber}`
- `200 OK` con el mismo esquema de pago, o `404 Not Found`.

### S5 — Idempotencia
- REST: `order_number` UNIQUE. Un reintento con el mismo `orderNumber` devuelve el pago existente (mismo `paymentId`/`status`), sin crear otro ni volver a cobrar.
- RabbitMQ: `payment_inbox_events.event_id` UNIQUE dentro de la transacción que procesa el mensaje; duplicado → ACK sin reprocesar.

### S6 — RabbitMQ consumidor
- Consume `orders.payment.queue`.
- Routing keys: `order.inventory.reserved.v1`, `order.payment.requested.v1`, `order.compensation.requested.v1`.
- Valida envelope (`eventId`, `eventType`, `eventVersion`, `occurredAt`, `correlationId`, `aggregateId`, `producer`, `payload`).
- Logs estructurados con `cid=<correlationId>`.
- `order.compensation.requested.v1`: marca el pago `VOIDED`/`REFUNDED` de forma idempotente si existía un cobro autorizado.
- Sin `simulateOutcome` en el evento: usa `PAYMENT_FORCE_OUTCOME` (default `AUTHORIZE`).

### S7 — RabbitMQ productor
- Publica en `sdcc.orders.events` (`topic`, durable):
  - `order.payment.authorized.v1`
  - `order.payment.rejected.v1`
- Envelope obligatorio:
```json
{
  "eventId": "550e8400-e29b-41d4-a716-446655440000",
  "eventType": "order.payment.authorized",
  "eventVersion": "v1",
  "occurredAt": "2026-12-07T20:00:00Z",
  "correlationId": "cid-12345",
  "aggregateId": "ORD-abc123",
  "producer": "payment-service",
  "payload": {
    "orderNumber": "ORD-abc123",
    "paymentId": "pay-9f8e7d6c",
    "status": "AUTHORIZED",
    "amount": 3799.98
  }
}
```
- Publicación `persistent` y `mandatory`; log de `eventId`/`routingKey`.

### S8 — Adaptador REST Java (`order-service`)
- `RestPaymentStepClient implements PaymentStepClient`.
- Base URL: `sdcc.payment.base-url` (`SDCC_PAYMENT_BASE_URL`, default `http://payment-service:8084`).
- Timeouts: `sdcc.payment.connect-timeout` (default `300ms`), `sdcc.payment.read-timeout` (default `1200ms`).
- Cabeceras: `Content-Type`, `X-Correlation-Id`, `Idempotency-Key: <orderNumber>`.
- Body: `{ orderNumber, customerEmail, amount, currency: "USD" }`.
- Traducción:
  - `200` + `status=AUTHORIZED` → `PaymentResult(paymentId, AUTHORIZED)`.
  - `402`/`422` → `PaymentResult(paymentId, REJECTED)` (NO lanzar `SagaStepRejectedException`; el orquestador ya compensa cuando el status no es `AUTHORIZED`).
  - timeout / conexión / `5xx` / respuesta inválida → `RuntimeException` de dominio (el orquestador compensa y responde `422`).
- `RestClient` **sin** `@LoadBalanced` (Python no se registra en Eureka).

### S9 — Selección de bean
- Adaptador real activo por defecto: `sdcc.payment.enabled=true` (`matchIfMissing=true`).
- Stub `DefaultPaymentStepClient` solo con `sdcc.payment.enabled=false`.
- Evitar la fragilidad de `@ConditionalOnMissingBean` entre beans de usuario: usar `@ConditionalOnProperty` mutuamente excluyentes.

### S10 — Presupuesto de tiempo
- El flujo `POST /api/orders` ahora encadena inventario + pago (+ fulfillment futuro).
- Ajustar `resilience4j.timelimiter` del Gateway (p. ej. `6s`) y `slow-call-duration-threshold`, o justificar presupuesto menor. Documentar: `connect + read` de inventario (≈2 s) + pago (≈1.5 s) + escritura < timelimiter.

### S11 — Instrucciones/scripts
- `scripts/payment/authorize.sh` → curl `simulateOutcome=AUTHORIZE` → `200 AUTHORIZED`.
- `scripts/payment/reject.sh` → curl `simulateOutcome=REJECT` → `402/422 REJECTED`.
- `scripts/payment/publish-sample-event.sh` → publica `order.payment.requested.v1` a `sdcc.orders.events` (demuestra el consumidor sin depender de G6).
- Sección en `README.md` o `docs/` con los pasos.

### S12 — Tests
- Python:
  - Unit: autorización, rechazo, idempotencia REST, envelope de eventos, dedupe por `eventId`.
  - Integración: Postgres real (Testcontainers o DB del compose) y RabbitMQ real o mock; persistencia y publicación.
- Java:
  - `RestPaymentStepClientTest` con `MockRestServiceServer`: 200, 402/422, timeout, 5xx.
  - `OrderSagaOrchestratorTest` ya cubre compensación con `PaymentStepClient` mockeado; mantener verde.
- Opcional: smoke en `scripts/ci/compose-smoke.sh` (crear pedido con `simulateOutcome`).

### S13 — Publicador de Outbox (`order-service`)  *(ex-G6) — ✅ YA IMPLEMENTADO upstream (#27)*

> Ya en `develop` (#27): `OutboxDispatcher`, `OutboxPublisher`, `RabbitOutboxPublisher`, `OutboxProperties`, `OutboxPublishException` y tests (`OutboxDispatcherTest`, `RabbitOutboxPublisherTest`). **No reimplementar.** Solo verificar `spring.rabbitmq.*` / `sdcc.outbox.*` en `application.yml` y su env en Compose.

- Añadir `spring-boot-starter-amqp` a `order-service`; configurar `spring.rabbitmq.*` (host, port, user, password, vhost) vía env.
- `OutboxPublisher` `@Scheduled` (o `ApplicationRunner` + scheduler) que:
  - Lee `outboxEventRepository.findTop50ByStatusOrderByCreatedAtAsc(PENDING)`.
  - Publica cada evento a `sdcc.orders.events` con su `routingKey` persistido, usando el envelope ya guardado (`eventId`, `eventType`, `eventVersion`, `correlationId`, `aggregateId`, `producer`, `payload`).
  - Marca `OutboxStatus.PUBLISHED` y setea `publishedAt`; en fallo incrementa `retryCount` y deja `PENDING` (backoff acotado).
  - Publicación `persistent`; log `eventId`/`routingKey`/`cid`.
- Idempotente y seguro ante reintentos (consumidor Python deduplica por `eventId`).
- Propiedad de activación `sdcc.outbox.publisher.enabled` (default `true`).

### S14 — Consumidor Java de eventos de pago (`order-service`)  *(ex-G7, ahora en alcance)*
- `@RabbitListener` sobre `orders.saga.events.queue` para `order.payment.authorized.v1` y `order.payment.rejected.v1`.
- Dedupe por `eventId` con `InboxProcessedEvent` dentro de la misma transacción.
- **Restricción de autoridad:** la transición de la Saga es responsabilidad del `OrderSagaOrchestrator` síncrono (REST). Este consumidor:
  - Registra el evento y loguea `cid`/`orderNumber`/`status` (observabilidad).
  - Solo dispara compensación si la Saga está en un estado de pago pendiente (guard por `SagaStatus`); nunca re-avanza una Saga ya completada/fallida.
- ACK manual tras procesar; NACK/requeue o DLQ (`sdcc.orders.dlx`) en error no recuperable.

---

## Tasks

| ID | Tarea | Specs | Archivos principales | Hecho cuando |
|----|-------|-------|----------------------|--------------|
| A | Scaffold del servicio Python + Dockerfile + health | S1 | `src/payment-service/` | `docker compose up payment-service` responde `/health` |
| B | Esquema `payments_db` + tablas idempotentes | S2 | init SQL, `src/payment-service/db` | tablas creadas; reejecución no falla |
| C | Dominio + persistencia + REST autorizar/consultar | S3,S4,S5 | `src/payment-service/api`, `services` | authorize/reject/get con idempotencia |
| D | RabbitMQ consumidor + productor + inbox | S6,S7 | `src/payment-service/messaging` | evento de muestra procesado y evento publicado con envelope |
| E | Adaptador REST Java + config + wiring | S8,S9 | `src/order-service/.../saga`, `application.yml` | pedido real usa el adaptador; timeout/rechazo compensa |
| F | Compose + env + presupuesto Gateway + scripts + docs + tests | S10,S11,S12 | `compose.yaml`, `.env.example`, gateway yml, `scripts/payment`, `README.md` | scripts reproducen AUTHORIZE/REJECT; CI verde |
| G | Publicador de Outbox a RabbitMQ (`order-service`) | S13 | `order-service/.../outbox`, `pom.xml`, `application.yml` | ✅ Hecho upstream en `develop` (#27); solo verificar config |
| H | Consumidor Java de eventos de pago (idempotente, sin re-dirigir Saga) | S14 | `order-service/.../saga`, `application.yml` | evento consumido, dedupe por `eventId`, sin doble transición |

### Dependencias entre tareas
- B depende de A.
- C depende de B.
- D depende de C.
- E depende de C (contrato vivo) y puede avanzar en paralelo a D.
- G: ya resuelto upstream (#27). No bloquea.
- H depende de D (consume lo que Python publica). Decisión pendiente: H es opcional y de bajo valor si la Saga sigue siendo síncrona por REST.
- F cierra el feature (incluye el smoke de G/H).

### Prerrequisitos / fuera de alcance de #24 (documentar en el PR)
- **P3:** `fulfillment-service` (#25) para cerrar el E2E completo.
- Integración gRPC Java↔Go: #26 (issue aparte).
- Reembolso real: se implementa como cambio de estado idempotente (`VOIDED`/`REFUNDED`), no como pasarela externa.

---

## Definition of Done

- [ ] `POST /api/payments` persiste pago con `status` y referencia a `orderNumber`/`correlationId`.
- [ ] `simulateOutcome=AUTHORIZE` → `200 AUTHORIZED`; `simulateOutcome=REJECT` → `402/422 REJECTED`.
- [ ] Reintento con mismo `Idempotency-Key`/`orderNumber` no duplica pago.
- [ ] `GET /api/payments/{orderNumber}` responde `200`/`404`.
- [ ] Consumidor `orders.payment.queue` procesa `order.inventory.reserved.v1`, `order.payment.requested.v1`, `order.compensation.requested.v1` con dedupe por `eventId`.
- [ ] Productor publica `order.payment.authorized.v1`/`order.payment.rejected.v1` con envelope completo.
- [ ] `order-service` invoca el REST real; timeout/5xx compensa la Saga (`422`), rechazo compensa (`422`).
- [x] Eventos `PENDING` del Outbox se publican a RabbitMQ y pasan a `PUBLISHED` (Task G) — cubierto upstream por #27 en `develop`.
- [ ] Consumidor Java de eventos de pago deduplica por `eventId` y no produce doble transición de Saga (Task H).
- [ ] `docker compose up --build` levanta `payment-service` healthy.
- [ ] Scripts demuestran autorización y rechazo.
- [ ] Tests Python y `mvn verify -pl order-service` verdes.
- [ ] README/docs actualizados (endpoint, eventos, variables, scripts).

---

## Log

**L1 (2026-12-08) — Requerimiento original (verbatim):**

```
[I5] Implementar servicio Python de pagos con REST y RabbitMQ
 #24

## Objetivo
Agregar una responsabilidad real de pagos simulados con persistencia propia.

## Alcance
- Servicio Flask o FastAPI en Compose.
- Endpoint REST útil invocado por Java, distinto de publicar eventos.
- Consumir/publicar eventos de negocio según contratos; simular autorización/rechazo de forma controlable para pruebas.
- Idempotencia por eventId/identificador de operación y logs con correlationId.

## Criterios de aceptación
- Pago queda persistido con estado y referencia al pedido/correlationId.
- Java realiza la llamada REST en el flujo real y maneja timeout/error.
- Python participa como consumidor RabbitMQ y productor/consumidor según el contrato aprobado.
- Instrucciones/scripts muestran autorización y rechazo.

## Dependencias y paralelismo
Depende de #20, #21. Puede avanzar en paralelo con #22, #23 y #25 cuando contratos e infraestructura estén disponibles.
```

**L2 (2026-12-08) — Corrección del usuario (verbatim):**

```
de ser posible seria mejor incluirlos, ya que las otras tareas que debemos resolver son: 
[I7] Integrar cliente gRPC Java con deadline y manejo de indisponibilidad
 #26
...
Depende de #25. Puede integrarse en paralelo con #24 y #27 cuando Go esté disponible.
```

**Decisión:** se autoriza incluir el publicador de Outbox (G → Task G/S13) y el consumidor Java de eventos de pago (H → Task H/S14) en #24. Se mantiene la autoridad síncrona REST de la Saga para evitar doble transición. #26 (gRPC) queda fuera de #24.

**L3 (2026-12-08) — Sincronización con `develop`:**

Tras `git merge --ff-only origin/develop` (HEAD `e50c86c` → `0c4faad`), se confirma:
- ✅ **Task G (S13) ya implementado upstream**: #27 `feat/i8-outbox-dispatcher` → `OutboxDispatcher`, `RabbitOutboxPublisher` (+ publisher confirms/recovery) y tests. Se retira de #24; solo verificar config.
- ✅ `fulfillment-service` (#25) ya está en `develop` (Go gRPC + Pact) y agrega `fulfillment_db` (NO `payments_db`).
- ✅ `payment-service` Python (Tasks A-F) está 100% implementado: scaffold, `payments_db`, REST (POST/GET), RabbitMQ consumidor/productor, adaptador REST Java, Compose, scripts, tests.
- ✅ **Task H (S14) implementada:** `PaymentEventConsumer` (`@RabbitListener` sobre `orders.saga.events.queue`) con dedupe por `eventId` e `InboxProcessedEvent`, observabilidad, NACK/requeue en error.

**L4 (2026-12-08) — Decisión de cerrar #24 con Task H implementada:**

Se implementa Task H (consumidor Java idempotente) para completar el flujo de observabilidad de eventos de pago, aunque la autoridad de transición de Saga permanece síncrona (REST). Restricción de diseño respetada: consumidor solo registra/loguea; no re-dirige Saga completada.
