# ODD — I5-03: Verificación de pacto de payment-service y CI

**Objetivo:** que `payment-service` verifique el pacto `fulfillment-service-payment-service.json` como proveedor y que exista CI para sus tests.
**Rama propuesta:** `feature/i5-03-pact-ci`
**Estrategia de entrega:** `ask-on-risk`
**Test runner:** `pytest` (Python) + verificación de pacto
**Depende de:** I5 (payment-service publica `order.payment.authorized.v1`).

> **Clasificación: ODD.** El contrato ya existe en el pacto; esto es verificación, no diseño nuevo.

---

## Contexto verificado
- `tests/pacts/fulfillment-service-payment-service.json`: consumer `fulfillment-service`, provider `payment-service`, mensaje asíncrono `order.payment.authorized` (spec V4).
- No existe `.github/workflows/ci-payment-service.yml`.

## Specs

### S0 — Sincronizar
- `git fetch origin --prune && git merge --ff-only origin/develop` y `pytest -q` verde.

### S1 — Verificación del proveedor
- Elegir la herramienta disponible (p. ej. `pact-python` o `pact_verifier` de Rust) y configurar la verificación del mensaje:
  - El evento publicado por `payment-service` debe tener `eventType=order.payment.authorized`, `eventVersion=v1`, `producer=payment-service`, `aggregateId=orderNumber` y payload `{orderNumber, paymentId, status, amount}`.
- Proveer el handler/message provider que devuelve un envelope real generado por `build_envelope` + `_publish_outcome`.

### S2 — Provider states
- Implementar los estados que el pacto declare (hoy no declara `providerStates`; si se agregan, cubrirlos).

### S3 — CI
- Crear `.github/workflows/ci-payment-service.yml`:
  - setup Python, `uv pip install -r requirements-dev.txt` (o `pip`),
  - `pytest -q`,
  - verificación de pacto (con broker o archivo local según lo que use el repo).
- Si el pacto se verifica contra archivo local, usar `tests/pacts/`.

### S4 — Sin cambios de contrato
- Si la verificación revela una diferencia, corregir el **productor** (payment), no el pacto, salvo que el pacto esté mal y se justifique con el equipo de fulfillment.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Sync + tests base | S0 | verdes |
| B | Configurar verificación del proveedor | S1 | el mensaje real verifica |
| C | Provider states | S2 | sin pendientes |
| D | Workflow de CI para payment | S3 | CI corre pytest + pacto |
| E | Corregir discrepancias del productor | S4 | pacto verde sin tocar el contrato |

## Definition of Done
- [ ] Pacto verificado por `payment-service` en local.
- [ ] `ci-payment-service.yml` corre en CI.
- [ ] Sin cambios de contrato no justificados.

## Log

**L1 (2026-12-08) — Requerimiento (verbatim):**

```
entonces puedes hacer un odd para cada uno de los puntos que hay que corregir para cuando terminen de implementar el resto de mis compañeros traerme los cambios y corregirlos
```

Punto asignado: pacto `fulfillment-service-payment-service` pendiente + ausencia de CI para payment-service.

**L2 (2026-12-08) — Avance:**

- `handlers.py`: extraído `build_payment_outcome_event(record)`; el productor y el test de pacto usan la misma construcción.
- `tests/test_pact_provider.py`: verifica el mensaje asíncrono del pacto contra el evento real de payment-service (sin broker). Valida `eventType`, `eventVersion`, `producer`, `aggregateId`, `correlationId` y cada campo del `payload`; de los dinámicos (`eventId`, `occurredAt`) solo exige presencia.
- `.github/workflows/ci-payment-service.yml`: pytest en `src/payment-service` con filtros de path (`src/payment-service/**`, `tests/pacts/**`).
- **Límite:** no se usa el framework Pact completo (no hay broker en CI); es una verificación de compatibilidad por archivo. Si se agrega un broker, migrar a `pact_verifier`.
