# Spec: [I8] Despachar Outbox con publisher confirms y recuperación (#27)

## Objetivo
Publicar eventos críticos desde `outbox_events` en `order-service` hacia RabbitMQ (`sdcc.orders.events`) sin perderlos cuando el broker no esté disponible, usando *publisher confirms*, mensajes persistentes y recuperación automática.

## Especificaciones (S1..S5)

- **S1 — Dependencia y configuración RabbitMQ en `order-service`**:
  - Agregar `spring-boot-starter-amqp` a `src/order-service/pom.xml`.
  - Configurar conexión RabbitMQ en `src/order-service/src/main/resources/application.yml` y `compose.yaml` con `publisher-confirm-type: correlated`, `publisher-returns: true`, `mandatory: true`, exchange `sdcc.orders.events` y propiedades configurables de polling/timeout/lote (`sdcc.outbox.*`).

- **S2 — Publicador AMQP con Publisher Confirms y Envelope estándar**:
  - Construir el envelope JSON estándar (`eventId`, `eventType`, `eventVersion`, `occurredAt`, `correlationId`, `aggregateId`, `producer: "order-service"`, `payload`) a partir de `OutboxEvent`.
  - Publicar mensajes persistentes (`MessageDeliveryMode.PERSISTENT`, `contentType: application/json`, `messageId: eventId`, `correlationId`) esperando confirmación del broker (`CorrelationData.getFuture().get(timeout)`).
  - Rechazar si el broker devuelve `NACK`, si el mensaje es `returned` (unroutable) o si vence el timeout.

- **S3 — Dispatcher Outbox con recuperación automática**:
  - Implementar `OutboxDispatcher` con `@Scheduled` (configurable y desactivable en tests unitarios) que consulte lotes de `outbox_events` en estado `PENDING` ordenados por `created_at` (en `PRIMARY`).
  - Marcar `PUBLISHED` y `published_at` **únicamente** después de recibir `ACK` de publisher confirm.
  - Ante error de conexión, timeout o `NACK`: incrementar `retry_count`, mantener en `PENDING` (o pasar a estado de fallo solo si supera máximo configurado si aplica, pero preservando recuperación al volver el broker) y reintentar automáticamente en el siguiente ciclo sin intervención manual.

- **S4 — Documentación de la ventana at-least-once y deduplicación**:
  - Documentar en `docs/architecture/RABBITMQ_TOPOLOGY.md` (o sección dedicada) la ventana **publicar → confirmar → caída antes de marcar `PUBLISHED`** (entrega *at-least-once*) y cómo la deduplicación por `eventId` en `inbox_processed_events` / `fulfillment_inbox_events` / `payment_inbox_events` evita duplicar efectos de negocio.

- **S5 — Pruebas unitarias e integración**:
  - Tests unitarios del `OutboxDispatcher` cubriendo: confirmación `ACK` marca `PUBLISHED`; broker caído / `NACK` / timeout mantiene `PENDING` e incrementa `retry_count`; recuperación automática al volver el broker; publicación repetida conserva el mismo `eventId`.
  - Ejecutar `mvn test` en `src/order-service` y verificar compilación y pruebas en verde.
