# ODD — I10-04: README y documentación de ejecución

**Objetivo:** que el README explique arquitectura, ownership, contratos, ejecución, pruebas y recuperación del reto actual sin duplicar los docs de arquitectura.
**Test runner:** verificación manual de cada comando sobre stack limpia.

> **Clasificación (01-qa-review): ODD.** Documentación; no cambia código.

---

## Contexto verificado
- `README.md` tiene estructura legacy §1–§8 (taller anterior: Eureka/LB/réplicas).
- Se conservan §2, §3, §5–§8; se reescriben §1 y §4.

## Specs

### S1 — Arquitectura
- Diagrama del flujo Saga: Gateway → order-service (orquestador) → inventory (REST) / payment (REST + RabbitMQ) / fulfillment (gRPC) + outbox/inbox.
- Enlace a `docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md`.

### S2 — Ownership (nuevo)
- Tabla: servicio | lenguaje | puerto | BD propia | publica | consume | expone.
- Bases: `orders_db`, `inventory_db`, `payments_db`, `fulfillment_db`.

### S3 — Contratos (resumen + enlaces, no copiar)
- REST: `POST /api/orders`, `GET /api/orders/{id}`, `GET /api/orders/{orderNumber}/saga`, inventory → `docs/api-contracts/API_CONTRACT.md`.
- Eventos: tabla eventType | productor | exchange/routing key | cola → `docs/architecture/RABBITMQ_TOPOLOGY.md`.
- gRPC: `PrepareOrder`, `GetPreparationStatus` → `src/proto/fulfillment.proto`.

### S4 — Instalación
- `cp .env.example .env`, tabla de variables clave, `docker compose up -d --build --wait`.
- Puertos: 8080 gateway, 8761 Eureka, 15672 RabbitMQ, 9090 gRPC, 8084 payment.

### S5 — Flujo P01-saga
- curl crear pedido con `X-Correlation-Id`, consultar saga, o `sh scripts/e2e/p01-saga-happy-path.sh`; salida esperada.

### S6 — Logs
- `docker compose logs -f | grep "cid=<id>"`; por evento `grep "eventId=<id>"`.

### S7 — Comandos RabbitMQ
- `rabbitmqctl list_queues name messages consumers`, `list_exchanges`, `list_bindings`.
- UI `http://localhost:15672`; inspección de `orders.dlq` (API de management si `rabbitmqadmin` no está).

### S8 — Comandos gRPC
- `grpcurl -plaintext -import-path src/proto -proto fulfillment.proto list`, `describe`, invocación de `GetPreparationStatus`.

### S9 — Recuperación
- Parar/arrancar payment/fulfillment (los mensajes quedan en cola), reinicio de RabbitMQ (colas durables + outbox reenvía), mensajes en DLQ (`x-last-error`), `down` vs `down -v`.

### S10 — Enlaces de documentación
- Añadir `RABBITMQ_TOPOLOGY`, `SAGA_DOMAIN_AND_CONTRACTS`, `src/proto`.

### S11 — Verificación
- Ejecutar cada comando del README una vez sobre stack limpia (`down -v && up`) y pegar salida en `docs/evidencias/README-commands.log`.

---

## Tasks

| ID | Tarea | Specs | Hecho cuando |
|----|-------|-------|--------------|
| A | Reestructurar §1 + ownership + contratos | S1-S3 | secciones escritas |
| B | §4 instalación/puertos | S4 | comandos válidos |
| C | Flujo P01-saga + logs | S5-S6 | reproducible |
| D | RabbitMQ + gRPC + recuperación | S7-S9 | comandos válidos |
| E | Enlaces + verificación | S10-S11 | evidencia guardada |

## Definition of Done
- [ ] README cubre S1–S11 sin duplicar docs.
- [ ] Comandos verificados y evidencia en `docs/evidencias/`.
- [ ] P01–P08 legados intactos.

## Log

**L1 (2026-12-08):** ver plan I10 §5 (README) y requerimiento de documentación de ejecución.
