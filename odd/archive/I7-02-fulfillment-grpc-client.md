# ODD — I7-02: Cliente gRPC Java de fulfillment con deadline e indisponibilidad

**Objetivo:** invocar `PrepareOrder` de Go desde la Saga real de `order-service`, con deadline explícito, errores coherentes cuando Go está caído y correlación de logs.
**Rama propuesta:** `feature/i7-02-grpc-client`
**Estrategia de entrega:** `ask-on-risk`
**Test runner:** `mvn -f src/pom.xml -pl order-service test` (+ E2E con Docker)
**Depende de:** I7-01 (stubs Java), #25 (Go en `develop`).

> **Clasificación (01-qa-review): ODD.** El puerto `FulfillmentStepClient` y la Saga ya existen (`OrderSagaOrchestrator.executeFulfillmentStep`); solo se reemplaza el stub por un adaptador gRPC.

---

## Ciclo de vida y autoridad
- `executeFulfillmentStep` ya compensa ante `SagaStepRejectedException`/`RuntimeException`. El adaptador **no** debe declarar éxito falso: si Go falla, lanza excepción.
- Un `FulfillmentResult.status != READY` ya se trata como rechazo en el orquestador.

## Specs

### S0 — Sincronizar
- `git fetch origin --prune && git merge --ff-only origin/develop`; tests base verdes.

### S1 — Adaptador
- `FulfillmentGrpcStepClient implements FulfillmentStepClient`.
- `ManagedChannel` a `host:port` desde `sdcc.fulfillment.host`/`port` (default `fulfillment-service:9090`), plaintext (`usePlaintext`). **Sin Eureka/LoadBalancer** (Go no se registra en Eureka).

### S2 — Deadline explícito
- Cada llamada con `stub.withDeadlineAfter(readTimeout)`, `readTimeout` configurable (default `1500ms`).
- No usar el stub sin deadline.

### S3 — Mapeo de request
- `PrepareOrderRequest`: `orderNumber`, `correlationId`, `items[{productCode, productName, quantity}]` desde `OrderItem`.
- Adjuntar metadata `x-correlation-id=<correlationId>` (el server Go la prioriza).

### S4 — Mapeo de respuesta
- `PreparationStatus.READY` → `FulfillmentResult(fulfillmentId, "READY")`.
- `FAILED` → `FulfillmentResult(fulfillmentId, "FAILED")` (el orquestador compensa).
- Respuesta nula → excepción, nunca `READY`.

### S5 — Manejo de indisponibilidad
- `StatusRuntimeException`:
  - `UNAVAILABLE` / `DEADLINE_EXCEEDED` → `FulfillmentUnavailableException` (RuntimeException).
  - `INVALID_ARGUMENT` → `IllegalArgumentException` de dominio.
  - Otros → `FulfillmentUnavailableException`.
- Prohibido retornar `READY` ante error.

### S6 — Política de reintento
- Decidir y documentar: **opción A** sin retry (el orquestador compensa), o **opción B** 1 retry solo para `UNAVAILABLE` dentro del deadline total.
- Recomendado A por simplicidad; registrar la decisión.

### S7 — Wiring
- `@ConditionalOnProperty(name="sdcc.fulfillment.enabled", havingValue="true", matchIfMissing=true)` para el adaptador.
- `DefaultFulfillmentStepClient` solo con `sdcc.fulfillment.enabled=false` (reemplaza `@ConditionalOnMissingBean`).

### S8 — Observabilidad
- Log `cid`, `orderNumber`, `status`, `elapsedMs` en éxito y error.

### S9 — Ciclo de vida
- Cerrar el `ManagedChannel` en `@PreDestroy`/shutdown.

### S10 — Tests
- READY feliz; FAILED; `UNAVAILABLE` (server caído) → excepción; `DEADLINE_EXCEEDED` → excepción; metadata propagada.
- Usar un servidor gRPC in-process o un stub falso; no exigir Go real en unit tests.

### S11 — E2E (con Docker)
- Con Go arriba: pedido → `CONFIRMED`.
- Con Go detenido (`docker stop fulfillment-service`): pedido → compensado (`CANCELLED`), nunca éxito falso.
- Restaurado Go: el siguiente pedido se procesa bien (reintento del proceso).

---

## Tasks

| ID | Tarea | Specs | Archivos principales | Hecho cuando |
|----|-------|-------|----------------------|--------------|
| A | Sync develop + tests base | S0 | — | verdes |
| B | Properties + canal + adapter con deadline y mapeos | S1-S4 | `order-service/.../saga` | llamada real responde |
| C | Mapeo de errores + política de retry | S5-S6 | idem | Go caído lanza excepción |
| D | Wiring por propiedad + shutdown | S7,S9 | `SagaClientsConfig`, `application.yml` | bean seleccionable |
| E | Observabilidad | S8 | idem | logs con cid/elapsed |
| F | Tests unitarios | S10 | `src/test/...` | 5 escenarios verdes |
| G | E2E arriba/abajo/restaurado | S11 | `odd/verification/` | evidencia escrita |

## Dependencias
- B depende de A e I7-01.
- C/E/F dependen de B.
- D depende de B.
- G cierra.

## Definition of Done
- [ ] Stubs Java usados desde el `.proto` (I7-01).
- [ ] Deadline explícito en toda llamada.
- [ ] Respuesta decide la transición de la Saga.
- [ ] Go detenido → error coherente y compensación, sin éxito falso.
- [ ] Go restaurado → el flujo vuelve a funcionar.
- [ ] Logs correlacionados con el pedido.
- [ ] Tests unitarios + evidencia E2E.

## Log

**L1 (2026-12-08) — Requerimiento (verbatim):**

```
[I7] Integrar cliente gRPC Java con deadline y manejo de indisponibilidad
 #26

## Objetivo
Invocar la operación gRPC de Go desde un flujo real de order-service.

## Criterios de aceptación
- Java usa stubs generados desde el `.proto` acordado.
- La llamada tiene deadline explícito y utiliza la respuesta para decidir la transición de negocio.
- Go detenido produce error/estado coherente; no se declara éxito falso.
- Al restaurar Go, el proceso puede reintentarse o concluir según la política acordada.
- Logs correlacionan la llamada con el pedido.

## Dependencias y paralelismo
Depende de #25. Puede integrarse en paralelo con #24 y #27 cuando Go esté disponible.
```

**L2 (2026-12-08) — Avance:**

- `FulfillmentGrpcStepClient` con `withDeadlineAfter` explícito, metadata `x-correlation-id`, mapeo READY/FAILED y errores: INVALID_ARGUMENT → `IllegalArgumentException`; UNAVAILABLE/DEADLINE_EXCEEDED/otros → `FulfillmentUnavailableException` (nunca devuelve READY ante error).
- `FulfillmentClientConfig`: `ManagedChannel` plaintext a `sdcc.fulfillment.host:port`, shutdown en cierre, `@ConditionalOnProperty`.
- `SagaClientsConfig`: stub solo con `sdcc.fulfillment.enabled=false`.
- `application.yml` + `compose.yaml`: `SDCC_FULFILLMENT_*`.
- Tests: 5 in-process (incluye deadline y metadata) + 2 de wiring.
- E2E Docker: Go arriba → 201; Go detenido → 422 compensado sin éxito falso; Go restaurado → 201 tras reconexión. Evidencia: `odd/verification/I7-02-grpc-e2e-2026-12-08.md`.

**L3 (2026-12-09) — Integración endurecida (PDD `order-fulfillment-grpc-client`):**

- El adaptador runtime es `GrpcFulfillmentStepClient`; el fake `DefaultFulfillmentStepClient` solo existe bajo `src/test`. Ya no hay propiedad para habilitar un falso `READY` en producción.
- Configuración vigente: `sdcc.fulfillment.grpc.host/port/deadline`, mapeada en Compose/Swarm a `SDCC_FULFILLMENT_GRPC_HOST/PORT/DEADLINE`.
- Ante `UNAVAILABLE` o `DEADLINE_EXCEEDED`, el cliente reconcilia con `GetPreparationStatus`; solo un `READY` confirmado evita la compensación de la Saga. Los estados no READY y los errores mantienen el rechazo/compensación.
- Compose incluye healthcheck con `grpc_health_probe` y `order-service` espera fulfillment healthy; Go publica `NOT_SERVING` antes de `GracefulStop`. El CI Go y la evidencia actual están en `pdd/progress/order-fulfillment-grpc-client.md`.
- Esta entrada actualiza el comportamiento del L2 histórico; no modifica ni reinterpreta sus resultados del 2026-12-08.
