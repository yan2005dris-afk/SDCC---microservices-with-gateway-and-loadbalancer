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
| Exchange de reintentos | `sdcc.orders.retry` | `direct`, `durable=true` | Cada binding usa como clave el nombre de la cola principal. |
| Cola de reintentos Pagos | `orders.payment.retry.queue` | Durable, TTL 5000 ms | Vuelve a `orders.payment.queue` por el exchange por defecto. |
| Cola de reintentos Preparación | `orders.fulfillment.retry.queue` | Durable, TTL 5000 ms | Vuelve a `orders.fulfillment.queue` por el exchange por defecto. |
| Cola de reintentos Saga | `orders.saga.events.retry.queue` | Durable, TTL 5000 ms | Vuelve a `orders.saga.events.queue` por el exchange por defecto. |

---

## 3. Dispatcher Outbox y entrega at-least-once

`order-service` consulta periódicamente los eventos `PENDING` de `outbox_events` en el primario y publica mensajes persistentes al exchange `sdcc.orders.events`. Cada fila se marca `PUBLISHED` y recibe `published_at` solo después de un publisher confirm `ACK` y de verificar que RabbitMQ no devolvió el mensaje. Ante desconexión, `NACK`, retorno o timeout, el dispatcher incrementa `retry_count`, conserva la fila `PENDING` y vuelve a intentarlo en los siguientes ciclos, incluso cuando RabbitMQ se recupere.

La entrega es **at-least-once**, no exactly-once: si RabbitMQ confirma el mensaje y el proceso cae antes de confirmar en PostgreSQL el cambio a `PUBLISHED`, la fila seguirá `PENDING` y se publicará nuevamente. Los reintentos conservan el mismo `eventId` y el mismo `messageId`; cada consumidor debe deduplicar usando ese identificador (por ejemplo, `inbox_processed_events`, `fulfillment_inbox_events` o `payment_inbox_events`) antes de aplicar efectos de negocio.

## 4. Reintentos de consumidores

```text
validar → inbox → efecto persistido → ACK
           └─ duplicado ────────────→ ACK
fallo permanente o reintentos agotados → NACK sin requeue → orders.dlq
fallo transitorio → publicar copia en retry → confirm → ACK original
                         │
                         ├─ copia: TTL 5 s → cola principal
                         └─ publicación fallida: NACK original sin requeue → orders.dlq
```

| Header | Tipo | Uso |
| :--- | :--- | :--- |
| `x-retry-count` | entero | Reintentos ya realizados (ausente = 0). |
| `x-last-error` | cadena (hasta 256 caracteres) | Error de la última republicación a retry. |

Se conservan el body, `messageId`, `correlationId` y `contentType`; la copia es persistente.
JSON inválido, campos requeridos faltantes, contratos no soportados, errores de validación y
violaciones de integridad que no representan duplicados se tratan como permanentes.
Los fallos de conexión, timeout, deadlock, serialización y publicación, y los errores no clasificados
se reintentan hasta `MESSAGING_MAX_RETRIES` (por defecto 3). El exchange es configurable mediante
`MESSAGING_RETRY_EXCHANGE`; cualquier alternativa debe tener los bindings correspondientes.

En brokers existentes, declara a mano el exchange, las colas y los bindings nuevos si las
definiciones iniciales no se cargan de nuevo. Para un entorno desechable, recrea el broker con
un volumen limpio (por ejemplo, baja el servicio RabbitMQ y elimina solo `rabbitmq_data`).
No uses una limpieza global de volúmenes en un entorno con datos que quieras conservar.
Aplica `docker/postgres/migrate-inbox-event-metadata.sql` en bases ya inicializadas.

Prueba manual en un entorno de desarrollo:

1. Publica un body malformado al exchange por defecto con routing key `orders.payment.queue`.
   Comprueba que aparece en `orders.dlq` sin pasar por retry.
2. Detén el Postgres de payment y publica un evento de pago válido nuevo por la misma cola.
   Busca tres logs `retry.scheduled` y luego la entrega en DLQ. Restablece Postgres al terminar.
3. Publica dos veces un evento válido con el mismo `eventId`. Comprueba una sola fila en
   `payment_inbox_events` para el ID y un solo pago para el pedido.

## 5. Cómo Inspeccionar RabbitMQ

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
4. **DLQ:** abre `orders.dlq` en Management UI y usa **Get messages** con modo de
   reencolado para inspeccionarla sin retirar mensajes. Revisa `x-death` (cola, motivo y
   contador) y `x-last-error` si el mensaje ya pasó por retry. Un rechazo en el primer intento
   no añade este último header.
