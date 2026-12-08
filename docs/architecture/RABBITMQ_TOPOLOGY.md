# Topología Durable de RabbitMQ (I2)

Este documento describe la configuración reproducible de RabbitMQ en `compose.yaml` y cómo inspeccionar su estado.

---

## 1. Configuración en Docker Compose

- **Servicio:** `rabbitmq` (`rabbitmq:3.13-management`)
- **DNS interno:** `rabbitmq:5672` (AMQP), `rabbitmq:15672` (Management UI / HTTP API). Ningún servicio usa IPs fijas.
- **Persistencia:** volumen `rabbitmq_data` montado en `/var/lib/rabbitmq`.
- **Healthcheck:** `rabbitmq-diagnostics -q ping`.
- **Declaración reproducible:** [`docker/rabbitmq/rabbitmq.conf`](../../docker/rabbitmq/rabbitmq.conf) carga [`docker/rabbitmq/definitions.json`](../../docker/rabbitmq/definitions.json) automáticamente al arranque.

---

## 2. Exchanges, Colas, Bindings y DLQ

| Elemento | Nombre | Tipo / Propiedad | Propósito |
| :--- | :--- | :--- | :--- |
| Exchange principal | `sdcc.orders.events` | `topic`, `durable=true` | Enrutamiento de eventos de negocio de pedidos/Saga. |
| Dead Letter Exchange | `sdcc.orders.dlx` | `topic`, `durable=true` | Recibe mensajes rechazados/expirados (`x-dead-letter-exchange`). |
| Cola Pagos | `orders.payment.queue` | `durable=true`, DLX=`sdcc.orders.dlx` | Consumida por `payment-service` (`order.inventory.reserved.v1`, `order.payment.requested.v1`, `order.compensation.requested.v1`). |
| Cola Preparación | `orders.fulfillment.queue` | `durable=true`, DLX=`sdcc.orders.dlx` | Consumida por `fulfillment-service` (`order.payment.authorized.v1`, `order.fulfillment.requested.v1`). |
| Cola Eventos Saga | `orders.saga.events.queue` | `durable=true`, DLX=`sdcc.orders.dlx` | Consumida por `order-service` (`order.payment.authorized.v1`, `order.payment.rejected.v1`, `order.fulfillment.completed.v1`, `order.fulfillment.failed.v1`). |
| Cola Auditoría | `orders.audit.queue` | `durable=true`, DLX=`sdcc.orders.dlx` | Eventos de ciclo de vida (`order.created.v1`, `order.completed.v1`, `order.compensated.v1`, `order.failed.v1`). |
| Dead Letter Queue | `orders.dlq` | `durable=true` | Binding `#` desde `sdcc.orders.dlx` para inspección de fallos. |

---

## 3. Dispatcher Outbox y entrega at-least-once

`order-service` consulta periódicamente los eventos `PENDING` de `outbox_events` en el primario y publica mensajes persistentes al exchange `sdcc.orders.events`. Cada fila se marca `PUBLISHED` y recibe `published_at` solo después de un publisher confirm `ACK` y de verificar que RabbitMQ no devolvió el mensaje. Ante desconexión, `NACK`, retorno o timeout, el dispatcher incrementa `retry_count`, conserva la fila `PENDING` y vuelve a intentarlo en los siguientes ciclos, incluso cuando RabbitMQ se recupere.

La entrega es **at-least-once**, no exactly-once: si RabbitMQ confirma el mensaje y el proceso cae antes de confirmar en PostgreSQL el cambio a `PUBLISHED`, la fila seguirá `PENDING` y se publicará nuevamente. Los reintentos conservan el mismo `eventId` y el mismo `messageId`; cada consumidor debe deduplicar usando ese identificador (por ejemplo, `inbox_processed_events`, `fulfillment_inbox_events` o `payment_inbox_events`) antes de aplicar efectos de negocio.

## 4. Cómo Inspeccionar RabbitMQ

1. **Consola Web (Management UI):**
   - Abrir `http://localhost:15672` (o el puerto configurado en `RABBITMQ_MGMT_PORT`).
   - Iniciar sesión con `RABBITMQ_USER` / `RABBITMQ_PASSWORD` definidos en el entorno.
2. **CLI dentro del contenedor:**
   ```bash
   docker compose exec rabbitmq rabbitmqctl list_exchanges
   docker compose exec rabbitmq rabbitmqctl list_queues name durable messages consumers
   docker compose exec rabbitmq rabbitmqctl list_bindings
   ```
3. **API HTTP de Management:**
   ```bash
   curl -u "<RABBITMQ_USER>" http://localhost:15672/api/queues
   ```
   *(Solicitará la contraseña definida en `RABBITMQ_PASSWORD` de forma interactiva).*
