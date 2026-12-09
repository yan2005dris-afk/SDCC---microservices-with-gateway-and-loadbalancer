# Plan PDD: Cliente gRPC real order-service → fulfillment-service

Status: progress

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

Cada check identifica spec(s), obligatoriedad, comando/job exacto, un único estado (`passed`, `failed`, `not_run` o `inconclusive`), código de salida/resultado, salida observada y enlace al log cuando existe.

- **S1** — Obligatorio: sí; estado: `passed`. Comandos: `bash scripts/check-fulfillment-proto-sync.sh` (exit 0) y `mvn -f pom.xml -pl order-service test` dentro de la compilación Maven en contenedor (exit 0). Salida: SHA-256 idéntico `f641779838bf2fbc7bd4ca4ac3a0a39984aaf47a0f69f6564bf88a814285e7c3` para el `.proto` canónico, Go y Java; Maven `BUILD SUCCESS`, generación y compilación de `FulfillmentServiceGrpc` verificadas por los imports y tests. [Log Maven](file:///home/yan2005dris-afk/.junie/sessions/session-261209-013514-yzhs/task-261209-013514-kxus/terminal-output/terminal-output-4372630490036842257.txt).
- **S2** — Obligatorio: sí; estado: `passed`. Check: `FulfillmentGrpcStepClientTest` incluido en `mvn -f pom.xml -pl order-service test` (exit 0). Salida observada: respuesta READY se mapea a éxito; headers `x-correlation-id` se propagan; UNAVAILABLE y DEADLINE_EXCEEDED reconciliados con READY confirmado retornan éxito; errores de transporte y estado no READY no producen éxito sintético.
- **S3** — Obligatorio: sí; estado: `passed`. Check: `FulfillmentClientWiringTest` incluido en `mvn -f pom.xml -pl order-service test` (exit 0). Salida observada: el bean por defecto es `GrpcFulfillmentStepClient`, `DefaultFulfillmentStepClient` no se registra y el antiguo `sdcc.fulfillment.enabled=false` no selecciona el fake.
- **S4** — Obligatorio: sí; estado: `passed`. Comandos: `docker compose config --quiet && docker stack config -c deploy/docker-stack.yml >/dev/null` (exit 0), `go test -count=1 ./...` (exit 0) y `PG_REPLICA2_PORT=15434 docker compose up -d --build --wait --wait-timeout 600` (exit 0). Salida: los manifests son válidos; el test gRPC observa SERVING y luego NOT_SERVING; la stack completa, fulfillment-service y order-service quedaron healthy. El puerto host alternativo evita colisionar con un contenedor preexistente en 5434.
- **S4 (intento con puertos por defecto)** — Obligatorio: no (limitación del host); estado: `inconclusive`. Comando: `docker compose up -d --build --wait --wait-timeout 600` (exit 1). Salida: `Bind for 0.0.0.0:5434 failed: port is already allocated`; no ejecutó el smoke. Se repitió con `PG_REPLICA2_PORT=15434` y pasó como arriba; los contenedores ajenos no se detuvieron.
- **S5** — Obligatorio: sí; estado: `passed`. Checks: `mvn -f pom.xml -pl order-service test` y `CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib" LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" go test -count=1 ./...` desde `src/fulfillment-service` (exit 0 en ambos). Salida: tests in-process pasan para READY, FAILED, UNSPECIFIED, PENDING, UNAVAILABLE, deadline reconciliado a READY y deadline sin fila; Go reporta `ok` para todos los paquetes con tests.
- **S6** — Obligatorio: sí; estado: `passed`. Comando: `bash scripts/ci/compose-smoke.sh` (exit 0). Salida: orden `ORD-97F5E8BDDBEA` respondió CONFIRMED y tiene una fila READY en `fulfillment_db`; con fulfillment detenido se observó `order=CANCELLED saga=COMPENSATED` y cero filas fulfillment; el reinicio volvió a healthy. Salida completa capturada en la respuesta del comando de esta sesión; no se generó artefacto de log persistente.
- **S7 (pasos locales del workflow)** — Obligatorio: sí; estado: `passed`. Comando de preparación desde `src/fulfillment-service`: `go run github.com/pact-foundation/pact-go/v2@v2.9.1 install --libDir "$PWD/.pact/lib"` (exit 0; `libpact_ffi` v0.5.12 satisface `>=0.5.12, <0.6.0`). Después, con `CGO_LDFLAGS="-L$PWD/.pact/lib -Wl,-rpath,$PWD/.pact/lib"` y `LD_LIBRARY_PATH="$PWD/.pact/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"`, `go vet ./...`, `go build ./...` y `go test -count=1 ./...` (exit 0 cada uno). Salida: vet/build sin errores y todos los paquetes con tests en `ok`.
- **S7 (ejecución CI hospedada)** — Obligatorio: sí; estado: `not_run`. Job exacto: `.github/workflows/ci-fulfillment-service.yml`, `build-and-test` / `Vet, Build & Test (incl. Pact V4)`. Motivo: no se despachó un run de GitHub Actions desde el worktree; no hay resultado ni log remoto. No se infiere verde de CI a partir de las ejecuciones locales.
- **S8** — Obligatorio: sí; estado: `passed`. Comandos: `pandorx memory search 'fulfillment service gRPC READY reconciliation health shutdown' --workspace '/home/yan2005dris-afk/Documentos/GitHub/SDCC---microservices-with-gateway-and-loadbalancer' --db '/home/yan2005dris-afk/.pandorx/projects/sdcc-microservices-with-gateway-and-loadbalancer-9ac3c4aa/pandorx.db' --source memory` (exit 0) encontró la decisión `use-real-fulfillment-grpc-with-status-reconciliation`; `pandorx memory remember --from-json - --workspace '/home/yan2005dris-afk/Documentos/GitHub/SDCC---microservices-with-gateway-and-loadbalancer'` (exit 0) guardó `bind-the-order-service-fulfillment-grpc-client-under-sdcc-fulfillment-grpc`, estado approved, provenance `repository_evidence`. Se actualizaron `docs/api-contracts/API_CONTRACT.md`, `docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md`, `src/fulfillment-service/README.md` y se añadieron addenda actuales en `odd/tasks/I7-02-fulfillment-grpc-client.md` y `odd/verification/I7-02-grpc-e2e-2026-12-08.md`, preservando el registro histórico.
- **S9** — Obligatorio: sí; estado: `passed`. Comando ejecutado manualmente: `bash scripts/ci/compose-smoke.sh` (exit 0) después de levantar el stack real. Salida observada: orden confirmada y fila READY persistida, caída de fulfillment provoca compensación sin fila falsa, el servicio vuelve a healthy tras reiniciarse y la nueva orden `ORD-69C73B44BCE0` queda CONFIRMED con fulfillment READY.

## Notas

- **Orden recomendado**: S1 → S2 → S3 → S5 → S4 → S6 → S7 → S8 → S9. Las pruebas unitarias (S5) deben existir antes de tocar la Saga real.
- **Riesgo principal**: la reconciliación en la Saga. Si `PrepareOrder` expira pero `GetPreparationStatus` responde `READY`, se debe tratar como éxito; si el servicio está caído, ambas fallan y la Saga debe compensar (nunca confirmar).
- **Outside scope**: la escena Remotion del video y el render (`video-demo/`); no se tocan.
- **Convenciones**: Java 21 + Spring Boot; `mvn -f src/pom.xml spotless:apply` y `checkstyle:check` antes de cerrar; Go con `gofmt`/`go vet`; no introducir secretos ni IPs fijas.
- El `.proto` canónico es `docs/api-contracts/proto/fulfillment.proto`; cualquier copia debe verificarse contra él en CI.
- Checkstyle informa 27 advertencias preexistentes (principalmente Javadocs ausentes y dos imports wildcard); `failOnViolation=false`, por lo que `checkstyle:check` devuelve 0. Spotless pasa.