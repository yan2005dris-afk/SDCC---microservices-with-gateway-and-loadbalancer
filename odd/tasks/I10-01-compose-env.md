# ODD — I10-01: Compose (healthcheck Go, depends_on, logging) + .env.example

**Objetivo:** dejar `docker compose up -d --build --wait` reproducible y con toda variable documentada.
**Rama:** actual (`feature/i7-01-proto-stubs`, puntos I10 en esta rama).
**Test runner:** `docker compose config -q` + `bash scripts/ci/check-env-example.sh` + `docker compose up --wait`.
**Depende de:** I9 mergeado (ya en `develop`).

> **Clasificación (01-qa-review): ODD.** Sin entidad, endpoint ni contrato nuevo; solo integración y config.

---

## Contexto verificado
- `fulfillment-service` no tiene healthcheck; su imagen es **distroless static** (`gcr.io/distroless/static-debian12:nonroot`), sin shell ni `nc`.
- El servidor Go **sí registra** `grpc.health.v1` (`health.NewServer()` + `RegisterHealthServer` en `adapters/grpc/server.go`).
- `order-service-1/2` ya dependen de `rabbitmq` y `payment-service`; **falta** `fulfillment-service`.
- `compose.yaml` usa hoy 28 variables `${...}`.
- `.env.example` **no es legible** por la regla de permisos `*.env.*` → ver bloqueo.

---

## Specs

### S0 — Base
- `git merge origin/develop` ya realizado. `docker compose config -q` en verde antes de editar.

### S1 — Healthcheck de fulfillment-service
- Copiar `grpc_health_probe` (versión fijada) en el stage builder (`go install github.com/grpc-ecosystem/grpc-health-probe@<ver>`) y al distroless.
- `healthcheck: test: ["CMD", "/grpc_health_probe", "-addr=:9090"]`, `interval: 10s`, `timeout: 5s`, `retries: 5`, `start_period: 15s`.
- No crear lógica de negocio nueva.

### S2 — depends_on
- `order-service-1/2`: añadir `fulfillment-service: condition: service_healthy` (mantener postgres, eureka, rabbitmq, payment, inventory).
- No añadir servicios nuevos ni cambiar puertos internos.

### S3 — Rotación de logs
- Ancla `x-logging: &default-logging {driver: json-file, options: {max-size: "10m", max-file: "3"}}` y `logging: *default-logging` en cada servicio (stdout intacto).

### S4 — .env.example
- Documentar **todas** las variables de `compose.yaml` con los mismos defaults y valores ficticios.
- Regla: ninguna `*PASSWORD*` con valor que parezca credencial real (usar `*_demo_change_me`).

### S5 — Script de guardia
- `scripts/ci/check-env-example.sh` (POSIX sh): compara las claves `${...}` de compose con `.env.example`; falla listando faltantes.
- Regla 2: falla si una `*PASSWORD*=` no contiene `demo`/`change_me`.
- Casos: (a) todo presente → 0; (b) quitar una var → 1; (c) password `secret123` → 1.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Healthcheck Go | S1 | `docker compose ps` fulfillment `healthy` |
| B | depends_on | S2 | order-service espera fulfillment healthy |
| C | Logging anchor | S3 | `config -q` OK y cada servicio con logging |
| D | `.env.example` | S4 | todas las claves presentes |
| E | Script de guardia | S5 | los 3 casos se comportan como se espera |
| F | Validación | S0 | `up --wait` exit 0 + todo healthy |

## Bloqueo
- **N1:** la regla de permisos `*.env.*` impide leer/editar `.env.example`. Se necesita habilitarlo o el contenido pegado por el usuario.

## Definition of Done
- [ ] `docker compose up -d --build --wait` exit 0, todos `healthy`.
- [ ] `.env.example` sin secretos y completo.
- [ ] `check-env-example.sh` PASS y sus 3 casos.

## Log

**L1 (2026-12-08):**
```
[I10] Integrar servicios, Compose y documentación de ejecución
… verificar depends_on; fulfillment-service sin healthcheck ⇒ --wait no garantiza gRPC listo.
… faltan 16 vars en .env.example.
```
