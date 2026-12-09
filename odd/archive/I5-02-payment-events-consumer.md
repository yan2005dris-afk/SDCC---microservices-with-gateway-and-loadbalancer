# ODD — I5-02: Consumidor Java de eventos de pago (Task H)

**Objetivo:** decidir e implementar (o declarar fuera de alcance) el consumidor Java de `order.payment.authorized.v1` / `order.payment.rejected.v1` sin duplicar la transición síncrona de la Saga.
**Rama propuesta:** `feature/i5-02-payment-events-consumer`
**Estrategia de entrega:** `ask-on-risk`
**Test runner:** `mvn -f src/pom.xml -pl order-service test`
**Depende de:** I5 (payment-service publica los eventos), #27 (RabbitMQ en order-service).

> **Clasificación: ODD.** La Saga ya está diseñada y es síncrona por REST; esto es un ajuste acotado, no un rediseño.

---

## Decisión previa (obligatoria)
Elegir **una** opción y registrarla en el Log antes de implementar:

1. **Implementar** el consumidor (riesgo: doble transición si no se guarda por estado).
2. **Declarar fuera de alcance** y archivar este ODD (la Saga síncrona por REST ya cubre el flujo).

La recomendación del verifier es la opción 2 mientras la Saga sea síncrona por REST; solo implementar si se necesita desacoplar o reconciliar pagos asíncronos.

---

## Specs (solo si se elige implementar)

### S0 — Sincronizar
- `git fetch origin --prune && git merge --ff-only origin/develop` y tests base verdes.

### S1 — Listener
- `@RabbitListener(queues = "orders.saga.events.queue")` para `order.payment.authorized.v1` y `order.payment.rejected.v1`.

### S2 — Idempotencia
- Dedupe por `eventId` reusando `IdempotentInboxService` / `InboxProcessedEvent` (no crear otro mecanismo).

### S3 — Guarda de autoridad
- Leer `SagaStatus` del pedido. Actuar **solo** si está en `PAYMENT_PENDING`.
- Nunca re-avanzar una Saga `COMPLETED`, `FAILED`, `COMPENSATED` o ya compensada.
- La transición normal sigue siendo del `OrderSagaOrchestrator` síncrono.

### S4 — Ack/errores
- ACK manual tras procesar; NACK a `sdcc.orders.dlx` en error no recuperable.
- `correlationId` en MDC/logs.

### S5 — Configuración
- `sdcc.payment.events.enabled` (default `false` hasta decisión) y test de wiring.

### S6 — Tests
- authorized en `PAYMENT_PENDING` → efecto esperado.
- duplicado por `eventId` → ignorado.
- evento obsoleto (Saga ya avanzada) → ignorado, sin excepción.
- rejected en `PAYMENT_PENDING` → compensación.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Decidir implementar o cerrar | decisión | registrado en Log |
| B | Sync develop + tests base | S0 | verdes |
| C | Listener + inbox + guarda | S1-S4 | evento procesado una sola vez |
| D | Config + wiring test | S5 | bean condicional testeado |
| E | Tests de comportamiento | S6 | 4 escenarios verdes |

## Definition of Done
- [ ] Decisión registrada.
- [ ] Si se implementa: listener idempotente, guardado por `SagaStatus`, sin doble transición, tests verdes.
- [ ] Si se descarta: ODD archivado en `odd/archive/` con la razón.

## Log

**L1 (2026-12-08) — Requerimiento (verbatim):**

```
entonces puedes hacer un odd para cada uno de los puntos que hay que corregir para cuando terminen de implementar el resto de mis compañeros traerme los cambios y corregirlos
```

Punto asignado: Task H (consumidor Java de eventos de pago), hoy diferida.

**L2 (2026-12-08) — Decisión y avance:**

El consumidor ya existía (`cb99c13`). Se decide **mantenerlo como consumidor de observabilidad idempotente** que NO dirige la Saga (la transición sigue siendo del orquestador síncrono REST). No se implementa compensación automática por evento rechazado: duplicaría el `release` de inventario y arriesgaría doble compensación.

Alineado con este ODD:
- S4: NACK sin requeue → DLX (`sdcc.orders.dlx`).
- S5: propiedad `sdcc.payment.events.enabled` (default `true`) + `@ConditionalOnProperty` + wiring test.
- S6: tests reales de `onMessage` (authorized en Saga terminada sin re-dirigir, duplicado por `eventId`, evento no-pago ignorado, fallo → nack sin requeue).
- `isPaymentEvent` ahora es `static` y el test usa la implementación real (antes duplicaba la lógica).

Pendiente por diseño: el escenario "rejected en PAYMENT_PENDING → compensación" de S6 queda delegado al orquestador.
