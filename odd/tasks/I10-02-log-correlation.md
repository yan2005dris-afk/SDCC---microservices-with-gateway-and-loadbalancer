# ODD — I10-02: Correlación `cid`/`eventId` en logs de la Saga

**Objetivo:** que una operación se pueda seguir por logs entre Java, Python y Go usando `cid` y `eventId`.
**Test runner:** `mvn -pl order-service test` · `pytest` · `go test` (con `rtk`).

> **Clasificación (01-qa-review): ODD.** Solo se agregan líneas de log; no cambia flujo de negocio.

---

## Contexto verificado
- Java: patrón `cid=%X{correlationId}` en `application.yml`.
- `PaymentEventConsumer` (post-I9) ya hace `MDC.put(correlationId)` y limpia en `finally`.
- Python: consumer loguea `eventId`/`cid`; publisher no. `basicConfig` sin timestamp.
- Go: consumer loguea; el handler gRPC y el dispatcher de Outbox pueden faltar.

## Formato común (una línea key=value)
`event=<accion> cid=<correlationId> eventId=<id> orderNumber=<n>`

---

## Specs

### S0
- Sync `develop` (ya hecho) y tests base verdes.

### S1 — Auditoría primero
- Revisar cada punto y **solo** agregar donde falte:

| Punto | Archivo | Requisito |
|---|---|---|
| Gateway entrada | `LoggingAndTracingGlobalFilter.java` | ya propaga `X-Correlation-Id` — verificar |
| Saga transición | `order-service/saga/*` | `event=saga.transition from= to= orderNumber=` (cid por MDC) |
| Outbox publish | `order-service/outbox/RabbitOutboxPublisher.java` | `event=outbox.published eventId= eventType=`; MDC desde la fila |
| Consumer saga | `PaymentEventConsumer.java` | MDC desde envelope al inicio, limpiar en `finally` |
| Payment consumer | `payment-service/.../consumer.py` | ya tiene `eventId`/`cid` |
| Payment publish | `payment-service/.../publisher.py` | `event=payment.result.published eventId= cid=` |
| Python logging | `main.py` | formato con `%(asctime)s` |
| gRPC server | `fulfillment-service/.../grpc` | `event=grpc.prepare_order orderNumber= cid=` (metadata `x-correlation-id`) |
| Go outbox dispatch | `cmd/server/main.go` | `event=outbox.published eventId= cid=` |

### S2 — Sin cambios de flujo
- Solo líneas de log; no alterar decisiones ni excepciones.

### S3 — Tests
- Java: `PaymentEventConsumerTest` con `OutputCaptureExtension` (`cid=`, `eventId=`, MDC limpio).
- Python: `caplog` contiene `eventId=`/`cid=` en proceso y publish.
- Go: logger a buffer, assert `eventId=`/`cid=`.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Auditoría documentada | S1 | tabla con huecos reales |
| B | Logs faltantes Java | S1 | tests verdes |
| C | Logs faltantes Python | S1 | caplog verde |
| D | Logs faltantes Go | S1 | go test verde |
| E | Tests por lenguaje (con `rtk`) | S3 | 3 suites verdes |

## Definition of Done
- [ ] Logs con `cid`/`eventId` en los puntos de la Saga.
- [ ] Tests de log por lenguaje.
- [ ] Sin cambios de flujo.

## Log

**L1 (2026-12-08):** ver plan I10 §3 (trazabilidad) y el requerimiento de documentación.
