# ODD — I5-01: Validación E2E de la stack completa y presupuesto del Gateway

**Objetivo:** validar `POST /api/orders` de punta a punta (Gateway → order-service → inventory + payment) con la stack completa levantada, medir latencia real y ajustar el `timelimiter` si hace falta.
**Rama propuesta:** `feature/i5-01-e2e`
**Estrategia de entrega:** `ask-on-risk`
**Test runner:** `mvn -f src/pom.xml -pl order-service test` + `docker compose` (smoke manual/Bruno)
**Depende de:** I5 (payment-service), #22/#23/#25/#27 en `develop`.

> **Clasificación: ODD.** No hay cambios de contrato; es verificación operativa y ajuste de configuración.

---

## Specs

### S0 — Sincronizar antes de empezar
- `git fetch origin --prune && git merge --ff-only origin/develop` (si falla, rebase manual y resolver).
- Re-ejecutar tests base: Python `pytest -q` y `mvn -pl order-service test` (JDK 21) en verde antes de tocar nada.

### S1 — Levantar la stack completa
- `docker compose up -d --build`.
- Todos los servicios `healthy`: `postgres-primary`, réplicas, `rabbitmq`, `eureka-server`, `api-gateway`, `order-service-1/2`, `inventory-service`, `fulfillment-service`, `payment-service`.
- Si un servicio no llega a healthy, registrar logs y no continuar como éxito.

### S2 — Pedido autorizado E2E
- `POST http://localhost:8080/api/orders` con un pedido válido (reusar el request de `tests/bruno/collection`; no inventar el JSON).
- Esperado: respuesta de pedido confirmado (`CONFIRMED`) y `payment-service` con el pago `AUTHORIZED` para ese `orderNumber` (`GET /api/payments/{orderNumber}`).
- Verificar en logs el `cid` compartido entre Gateway → order → payment.

### S3 — Pedido rechazado E2E
- Forzar rechazo: `PAYMENT_FORCE_OUTCOME=REJECT` en `payment-service` (o enviar `simulateOutcome` si el flujo lo propaga).
- Esperado: la Saga compensa, el pedido termina `CANCELLED`/`REJECTED`, el stock de inventario se libera y el pago no queda `AUTHORIZED`.

### S4 — Medir presupuesto
- Medir latencia de `POST /api/orders` (mínimo 10 repeticiones): p50/p95/max.
- Comparar contra `resilience4j.timelimiter` (hoy 6 s) y `slow-call-duration-threshold` (6 s).
- Si p95 se acerca al límite, subir el `timelimiter` o documentar el margen. Si sobra mucho, evaluar bajarlo.

### S5 — Documentar evidencia
- Escribir `odd/verification/I5-e2e-<fecha>.md` con comandos, resultados y números medidos.
- Actualizar `odd/tasks/I5-payment-service-apply-progress.md`.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Sync `develop` + tests base verdes | S0 | merge ff-only y suites verdes |
| B | `compose up --build`, todos healthy | S1 | `docker compose ps` sin unhealthy |
| C | Pedido autorizado E2E | S2 | pedido CONFIRMED + pago AUTHORIZED |
| D | Pedido rechazado E2E | S3 | pedido compensado + stock liberado |
| E | Medir latencia y decidir timelimiter | S4 | tabla p50/p95/max + decisión |
| F | Documentar evidencia | S5 | archivo de verificación + progress actualizado |

## Dependencias
- C y D dependen de B.
- E depende de C/D.
- F cierra.

## Definition of Done
- [ ] `develop` sincronizado y tests base verdes.
- [ ] Stack completa healthy.
- [ ] Pedido autorizado confirmado con pago persistido.
- [ ] Pedido rechazado compensado y stock liberado.
- [ ] Latencia medida y presupuesto documentado/ajustado.
- [ ] Evidencia escrita.

## Log

**L1 (2026-12-08) — Requerimiento (verbatim):**

```
entonces puedes hacer un odd para cada uno de los puntos que hay que corregir para cuando terminen de implementar el resto de mis compañeros traerme los cambios y corregirlos
```

Punto asignado: validación E2E con la stack completa y presupuesto del Gateway (S10 del ODD I5).
