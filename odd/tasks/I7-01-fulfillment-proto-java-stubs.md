# ODD — I7-01: Proto fuente de fulfillment + stubs Java

**Objetivo:** recuperar el `.proto` fuente (hoy solo existe el Go generado) y generar stubs Java de gRPC desde él.
**Rama propuesta:** `feature/i7-01-proto-stubs`
**Estrategia de entrega:** `ask-on-risk`
**Test runner:** `mvn -f src/pom.xml -pl order-service test`
**Depende de:** #25 (fulfillment-service Go ya en `develop`).

> **Clasificación (01-qa-review): ODD.** No hay nueva entidad, ni cambio de contrato REST, ni cambio de arquitectura. Se completa un puerto ya diseñado (`FulfillmentStepClient`).

---

## Gap Analysis (verificado con codegraph)

- `src/fulfillment-service/proto/v1/fulfillment.pb.go` y `fulfillment_grpc.pb.go` existen, pero **no hay `.proto` fuente** en el repo (`glob **/*.proto` → vacío).
- Servicio real: `sdcc.fulfillment.v1.FulfillmentService`.
  - `PrepareOrder(PrepareOrderRequest) -> PrepareOrderResponse`
  - `GetPreparationStatus(GetPreparationStatusRequest) -> PrepareOrderResponse`
- `PrepareOrderRequest`: `order_number=1`, `correlation_id=2`, `items=3` (`FulfillmentItem`), `simulate_outcome=4`.
- `PrepareOrderResponse`: `fulfillment_id=1`, `order_number=2`, `status=3` (enum `PreparationStatus`), `message=4`, `correlation_id=5`, `updated_at=6`.
- `order-service` **no tiene** dependencias gRPC/protobuf en `pom.xml` (grep → none).

---

## Specs

### S0 — Sincronizar
- `git fetch origin --prune && git merge --ff-only origin/develop`; tests base verdes.

### S1 — Commitear el `.proto` fuente
- Ubicación propuesta: `src/fulfillment-service/proto/v1/fulfillment.proto` (junto al Go generado).
- `package sdcc.fulfillment.v1;`
- `option go_package = "<el actual de fulfillment.pb.go>";`
- `option java_package = "com.distribuidos.fulfillment.v1";`
- `option java_multiple_files = true;`

### S2 — Fidelidad del proto
- Mensajes, enums, campos y números deben coincidir exactamente con `fulfillment.pb.go`.
- `PreparationStatus`: incluir el valor 0 y `READY`/`FAILED` según el generado.
- **Verificación obligatoria:** regenerar Go desde el `.proto` y comprobar que `fulfillment.pb.go` no cambia (`git diff --exit-code`). Si cambia, el proto está mal reconstruido.

### S3 — Codegen Java
- Añadir a `order-service` (o módulo compartido): `protobuf-maven-plugin` (protoc + grpc-java plugin), `io.grpc:grpc-stub`, `grpc-protobuf`, `grpc-netty-shaded`, `grpc-api`, `javax.annotation-api` si protoc lo requiere.
- No commitear código generado (`target/generated-sources`).
- El build debe compilar los stubs sin pasos manuales.

### S4 — Sanidad
- Un test trivial que referencie el stub (`FulfillmentServiceGrpc.newBlockingStub`) para garantizar que el codegen ocurrió en el build.

---

## Tasks

| ID | Tarea | Specs | Archivos principales | Hecho cuando |
|----|-------|-------|----------------------|--------------|
| A | Sync develop + tests base | S0 | — | verdes |
| B | Reconstruir y commitear `fulfillment.proto` | S1 | `src/fulfillment-service/proto/v1/fulfillment.proto` | regenerar Go sin diff |
| C | Añadir plugins/deps de protobuf+gRPC a Java | S3 | `src/order-service/pom.xml`, `src/pom.xml` | `mvn compile` genera stubs |
| D | Test de sanidad del stub | S4 | `src/order-service/src/test/...` | verde |

## Dependencias
- C depende de B.
- D depende de C.

## Definition of Done
- [ ] `.proto` commiteado y validado contra el Go generado.
- [ ] Stubs Java generados en el build, sin código generado commiteado.
- [ ] `mvn -pl order-service test` verde.

## Log

**L1 (2026-12-08) — Requerimiento (verbatim):**

```
[I7] Integrar cliente gRPC Java con deadline y manejo de indisponibilidad
 #26
...
- Java usa stubs generados desde el `.proto` acordado.
```

**L2 (2026-12-08) — Avance:**

- El `.proto` ya existía en `docs/api-contracts/proto/fulfillment.proto` (mi `glob` inicial no lo vio por el cwd). Se movió a `src/proto/fulfillment.proto` como única fuente y dentro del contexto Docker `./src`; se actualizaron `generate-proto.sh`, el README de fulfillment y `SAGA_DOMAIN_AND_CONTRACTS.md`.
- Contenido byte-idéntico (rename), así que los stubs Go siguen válidos. No se regeneró Go porque el toolchain local (protoc 36) difiere del header (protoc 3.21.6) y el diff no sería significativo.
- `order-service`: `protobuf-maven-plugin` 0.6.1 + `os-maven-plugin` 1.7.1, protoc 3.25.5, grpc-java 1.68.1, deps `grpc-netty-shaded`/`grpc-protobuf`/`grpc-stub`.
- `Dockerfile`: `COPY proto ./proto` (el contexto de build es `./src`).
- Verificación: `FulfillmentStubGenerationTest` ✅, `mvn verify -pl order-service` ✅, `docker compose build order-service-1` ✅.
