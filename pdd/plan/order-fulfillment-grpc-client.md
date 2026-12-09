# Plan PDD: Cliente gRPC real order-service → fulfillment-service

Status: plan

## Objetivo
Cablear el cliente gRPC real de `order-service` (Java) hacia `fulfillment-service` (Go) usando el contrato canónico `fulfillment.proto`, eliminar el stub que devuelve `READY` sin llamar a nadie, y cerrar configuración, healthcheck, pruebas y CI para que la integración Java → Go sea verificable de extremo a extremo. El video ya se grabó asumiendo esta integración: el objetivo es que el sistema real coincida con lo que el video declara.

## Contexto actual (brecha demostrada)
- `src/order-service/pom.xml` no tiene dependencias de gRPC/Protobuf ni generación desde el `.proto`.
- `DefaultFulfillmentStepClient` devuelve `new FulfillmentResult("ful-" + orderNumber, "READY")` sin hacer ninguna llamada. Es un falso éxito: la Saga confirmaría un fulfillment inexistente.
- No hay propiedades de conexión a fulfillment en `application.yml` ni variables en `compose.yaml` / `deploy/docker-stack.yml`.
- `fulfillment-service` no tiene healthcheck en `compose.yaml` y `order-service` no depende de él.
- No existe workflow CI para el servicio Go.
- El servidor Go (`internal/fulfillment/adapters/grpc/server.go`) y el contrato ya existen y están probados con grpcurl (P09/P10 verificados).

## Alcance

1. **Generación del contrato en order-service**: dependencias gRPC/Protobuf y `protobuf-maven-plugin`; copia sincronizada de `fulfillment.proto` dentro del módulo con verificación de que coincide con `docs/api-contracts/proto/fulfillment.proto`.
2. **Adaptador gRPC real** `GrpcFulfillmentStepClient implements FulfillmentStepClient`:
   - Canal configurable a `fulfillment-service:9090`, deadline por llamada y metadata `x-correlation-id`.
   - `PrepareOrder` mapeando `READY` a éxito y `FAILED`/`UNSPECIFIED`/`PENDING` a rechazo.
   - En `DEADLINE_EXCEEDED`/`UNAVAILABLE`, reconciliar con `GetPreparationStatus` antes de rechazar: si la orden ya está `READY`, tratarla como éxito; si no, rechazar.
   - Errores gRPC (`UNAVAILABLE`, `DEADLINE_EXCEEDED`, `INVALID_ARGUMENT`) se convierten en rechazo de la Saga, nunca en `READY` sintético.
3. **Wiring fail-closed**: el stub sale del código de producción (a `src/test` o perfil `test`); en runtime el único bean es el cliente real.
4. **Configuración e infraestructura**: propiedades `sdcc.fulfillment.grpc.host/port/deadline`, variables en compose para ambas instancias de order-service, healthcheck de `fulfillment-service` (`grpc_health_probe` en la imagen distroless), `depends_on` correspondiente, y `NOT_SERVING` al apagar el servidor Go antes del `GracefulStop`.
5. **Pruebas**: unitarias del cliente con servidor gRPC in-process (sin Docker) cubriendo todos los estados y errores; extensión del smoke test de Compose para crear una orden real y comprobar la fila en `fulfillment_db`.
6. **CI**: workflow del servicio Go (vet, build y tests incluidos los de Pact V4).
7. **Documentación**: actualizar los documentos existentes en `develop` que hoy afirman la integración como completada, y registrar la decisión en memoria.
8. **Verificación end-to-end** (P09 y P10) con el stack real y evidencia capturada.

## Criterios de aceptación (S1..S9)

- **S1** — `mvn -f src/pom.xml -pl order-service generate-sources` genera `FulfillmentServiceGrpc` y compila; el `.proto` del módulo es idéntico (sha256) al canónico.
- **S2** — `GrpcFulfillmentStepClient` realiza `PrepareOrder` real con deadline y `x-correlation-id`, y nunca devuelve `READY` sin respuesta `READY` del servidor o reconciliación `GetPreparationStatus` exitosa.
- **S3** — En el perfil por defecto no existe ningún bean que devuelva `READY` sin llamada; el stub solo está disponible en tests. Un test demuestra el wiring fail-closed.
- **S4** — `application.yml`, `compose.yaml` y `deploy/docker-stack.yml` configuran host/puerto/deadline; `fulfillment-service` tiene healthcheck y `order-service` depende de él; al recibir SIGTERM el health Go responde `NOT_SERVING` antes del drenaje.
- **S5** — Tests unitarios del cliente (servidor in-process): `READY` → éxito; `FAILED`, `UNSPECIFIED` y `PENDING` → rechazo; `UNAVAILABLE` → rechazo; `DEADLINE_EXCEEDED` con `GetPreparationStatus=READY` → éxito reconciliado; `DEADLINE_EXCEEDED` sin fila → rechazo.
- **S6** — El smoke test de Compose crea una orden por el Gateway y verifica la fila correspondiente en `fulfillment_db`; con el servicio detenido, la orden no queda confirmada (`CONFIRMED`) y la Saga compensa.
- **S7** — Existe `.github/workflows/ci-fulfillment-service.yml` con `go vet`, build y `go test ./...` (incluidos los contratos Pact V4) en verde.
- **S8** — Los documentos que afirmaban la integración como hecha reflejan el estado real (implementada) y no queda ningún `pendiente` sin justificar; memoria del proyecto registrada con la decisión.
- **S9** — Verificación end-to-end manual documentada: orden confirmada con fila en `fulfillment_db`; caída de fulfillment → error sin falso éxito y compensación; reinicio → `SERVING` y nueva orden confirmada.

## 8. Evidencia de verificación

*(Se completa durante la implementación: una entrada por spec con comando, exit code, salida observada y enlace a la salida cuando genere archivo.)*

- **S1** — estado: pendiente.
- **S2** — estado: pendiente.
- **S3** — estado: pendiente.
- **S4** — estado: pendiente.
- **S5** — estado: pendiente.
- **S6** — estado: pendiente.
- **S7** — estado: pendiente.
- **S8** — estado: pendiente.
- **S9** — estado: pendiente.

## Notas

- **Orden recomendado**: S1 → S2 → S3 → S5 → S4 → S6 → S7 → S8 → S9. Las pruebas unitarias (S5) deben existir antes de tocar la Saga real.
- **Riesgo principal**: la reconciliación en la Saga. Si `PrepareOrder` expira pero `GetPreparationStatus` responde `READY`, se debe tratar como éxito; si el servicio está caído, ambas fallan y la Saga debe compensar (nunca confirmar).
- **Outside scope**: la escena Remotion del video y el render (`video-demo/`); no se tocan.
- **Convenciones**: Java 21 + Spring Boot; `mvn -f src/pom.xml spotless:apply` y `checkstyle:check` antes de cerrar; Go con `gofmt`/`go vet`; no introducir secretos ni IPs fijas.
- El `.proto` canónico es `docs/api-contracts/proto/fulfillment.proto`; cualquier copia debe verificarse contra él en CI.
