# ODD — I10-03: Script E2E del flujo exitoso de Saga (P01-saga)

**Objetivo:** un script reproducible que demuestre pedido → reserva → pago autorizado → fulfillment preparado → saga `COMPLETED`.
**Test runner:** `bash scripts/e2e/p01-saga-happy-path.sh` con la stack levantada.

> **Clasificación (01-qa-review): ODD.** Script de verificación; no agrega endpoints ni eventos.

---

## Contexto verificado
- Endpoint de estado: `GET /api/orders/{orderNumber}/saga` (`OrderSagaController:58`).
- Cola DLQ real: `orders.dlq` (exchange `sdcc.orders.dlx`).
- `scripts/ci/compose-smoke.sh` ya corre en `ci-compose-smoke.yml` (no crear workflow nuevo).
- Payload válido: ver `tests/bruno/collection/02-crear-pedido.bru`.

## Specs

### S0
- Stack healthy (`docker compose up -d --build --wait`).

### S1 — Script POSIX
- `scripts/e2e/p01-saga-happy-path.sh`, env `GATEWAY_URL` (8080), `TIMEOUT_S` (60), `CID` (`p01-<ts>`).
- Funciones: `wait_http_ok`, `create_order`, `poll_saga`, `assert_logs`, `assert_no_dlq`.
- `create_order`: `POST /api/orders` con `X-Correlation-Id: $CID`; extrae `orderNumber` (jq o sed); acepta 201/202.

### S2 — Aserciones
- `poll_saga`: `GET /api/orders/{orderNumber}/saga` cada 2 s hasta `COMPLETED` o estado terminal fallido → exit 1.
- `assert_logs`: `docker compose logs --since 2m order-service-1 order-service-2 payment-service fulfillment-service | grep "cid=$CID"` con ≥1 línea en cada servicio.
- `assert_no_dlq`: `rabbitmqctl list_queues name messages | awk '$1=="orders.dlq"{exit $2!=0}'`.

### S3 — Casos
1. Stack sana → PASS (saga `COMPLETED`, mismo `cid` en ≥3 servicios, DLQ 0).
2. `PAYMENT_FORCE_OUTCOME=REJECT` → FAIL (saga compensada) — manual.
3. Gateway caído → FAIL por timeout con mensaje claro.

### S4 — CI
- Agregar a `scripts/ci/compose-smoke.sh`: `sh scripts/ci/check-env-example.sh && sh scripts/e2e/p01-saga-happy-path.sh` (tras el smoke existente).

### S5 — Evidencia
- Guardar salida en `docs/evidencias/P01-saga-happy-path.log`.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Script base + create_order | S1 | pedido creado |
| B | poll_saga + asserts | S2 | PASS con stack sana |
| C | Casos de fallo | S3 | detecta reject y gateway caído |
| D | Enganche CI | S4 | smoke corre el script |
| E | Evidencia | S5 | log guardado |

## Definition of Done
- [ ] P01-saga PASS reproducible y log en `docs/evidencias/`.
- [ ] El script falla cuando debe (no falsos positivos).

## Log

**L1 (2026-12-08):** ver plan I10 §4 (`scripts/e2e/p01-saga-happy-path.sh`).

**L2 (2026-12-08) — Avance y hallazgos:**

- Script `scripts/e2e/p01-saga-happy-path.sh` con `wait_http_ok`, `create_order`, `poll_saga` (usa `status`/`terminal`), `assert_logs` (cid en order/payment/fulfillment) y chequeo de DLQ.
- **Hallazgo 1:** `payment-service` no logueaba `cid` en la vía REST → se agregó `event=payment.authorized ... cid=` en `api.py`.
- **Hallazgo 2:** `order-service` publica `order.payment.authorized.v1` desde su Outbox con `producer=order-service`, y `PaymentEventConsumer` lo rechazaba como permanente → DLQ. Se cambió a **ignorar + ACK** (evento legítimo, no del pago) y se agregó test `foreignProducerEvent_acksWithoutInbox`.
- **Hallazgo 3:** en stack compartida el DLQ puede tener mensajes previos; `assert_no_dlq` se cambió a **sin crecimiento** (baseline → final), no a "vacío".
- Enganchado en `scripts/ci/compose-smoke.sh` sección 7.
- Evidencia: `docs/evidencias/P01-saga-happy-path.log` → **PASS**.
