# Apply Progress — I5 payment-service (#24)

**Rama:** `feature/i5-payment-service`
**ODD:** `odd/tasks/I5-payment-service.md`
**Fecha:** 2026-12-08

## Tasks

| ID | Estado | Evidencia |
|----|--------|-----------|
| A | [x] | `src/payment-service/` (FastAPI, Dockerfile, requirements, `/health`) |
| B | [x] | `payments_db` en init SQL + bootstrap; tablas `payments`, `payment_inbox_events` |
| C | [x] | `POST/GET /api/payments`, idempotencia por `order_number`, `simulateOutcome` |
| D | [x] | consumidor `orders.payment.queue`, productor `sdcc.orders.events`, inbox dedupe |
| E | [x] | `RestPaymentStepClient`, `PaymentClientConfig`, `ConditionalOnProperty` |
| F | [x] | compose, gateway 6s, scripts, README, init SQL |
| G | [x] (upstream) | ya en `develop` por #27 (`OutboxDispatcher`, `RabbitOutboxPublisher`) |
| H | [ ] (diferida) | consumidor Java de payment events: bajo valor mientras la Saga sea síncrona REST |

## Tests

- Python (`pytest`): **18 passed** (api, domain, envelope, handlers).
- Java (`mvn -pl order-service test`, JDK 21): **109 tests, 0 failures** (incluye `RestPaymentStepClientTest`: 3).

## Commits

- `fc00b73` feat(payment): add Python payment service with REST, persistence and RabbitMQ
- `cf07c47` feat(order): call payment-service over REST with timeouts and rejection mapping
- (este commit) chore(payment): wire compose, gateway budget, scripts and docs

## Blockers / limitaciones

- **Docker daemon no disponible** en el entorno: no se pudo ejecutar `docker compose build/up payment-service`. Sí se validó `docker compose config -q`.
- **Task H diferida** (no implementada): requeriría consumidor `@RabbitListener` en `order-service` con guard por `SagaStatus` para no duplicar la transición síncrona REST.
- `tests/pacts/fulfillment-service-payment-service.json` existe en `develop` pero payment-service aún no es proveedor de ese pacto.

## Próximo paso

Levantar el stack en un entorno con Docker (`docker compose up --build`) y correr el smoke de `scripts/payment/authorize.sh` / `reject.sh`.
