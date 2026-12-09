# Dominio Compartido, Máquina de Estados de Saga y Contratos (I1)

Este documento fija el diseño compartido entre los servicios Java (`order-service`, `inventory-service`), Python (`payment-service`) y Go (`fulfillment-service`), así como la mensajería asíncrona sobre RabbitMQ.

---

## 1. Autoridad de Datos (Database-per-Service)

Ningún microservicio accede directamente a la base de datos o tablas privadas de otro servicio. Toda interacción entre servicios ocurre mediante contratos explícitos (REST, gRPC o eventos en RabbitMQ).

| Dominio / Capacidad | Servicio Propietario | Tecnología | Base de Datos / Esquema | Tablas / Entidades Principales |
| :--- | :--- | :--- | :--- | :--- |
| **Pedidos, Saga, Outbox e Inbox** | `order-service` | Java 21 / Spring Boot | `orders_db` (PostgreSQL Primary + Réplicas WAL) | `orders`, `order_items`, `order_audit_logs`, `order_sagas`, `outbox_events`, `inbox_processed_events` |
| **Catálogo, Stock y Reservas** | `inventory-service` | Java 21 / Spring Boot | `inventory_db` (PostgreSQL Primary) | `inventory_products`, `stock_movement_history` |
| **Pagos y Autorizaciones** | `payment-service` | Python (FastAPI / Flask) | `payments_db` (PostgreSQL / SQLite dedicado) | `payments`, `payment_inbox_events` |
| **Preparación / Empaquetado** | `fulfillment-service` | Go (gRPC) | `fulfillment_db` (PostgreSQL / SQLite dedicado) | `fulfillments`, `fulfillment_inbox_events`, `fulfillment_outbox_events` |

---

## 2. Estados y Transiciones de la Saga de Pedidos

El orquestador de la Saga es **`order-service`**. El estado del pedido (`orders.status`) y el estado detallado de la Saga (`order_sagas.status`) se persisten en `orders_db` dentro de la misma transacción local junto con el evento correspondiente en `outbox_events`.

### 2.1 Estados de `order_sagas.status`

| Estado Saga | Tipo | Estado en `orders.status` | Descripción |
| :--- | :--- | :--- | :--- |
| `STARTED` | No terminal | `PENDING` | Pedido creado inicialmente; aún no se confirma reserva ni pago. |
| `INVENTORY_RESERVED` | No terminal | `PENDING` | Stock reservado en `inventory-service` (autoridad de stock). |
| `PAYMENT_PENDING` | No terminal | `PENDING` | Solicitud de autorización de pago enviada a `payment-service`. |
| `PAYMENT_AUTHORIZED` | No terminal | `PENDING` | Pago autorizado por `payment-service`. |
| `FULFILLMENT_PENDING` | No terminal | `PENDING` | Solicitud de preparación enviada a `fulfillment-service` (gRPC). |
| `COMPLETED` | **Terminal (Éxito)** | `CONFIRMED` | Inventario reservado, pago autorizado y preparación completada. |
| `COMPENSATING` | No terminal | `PENDING` | Fallo posterior a la reserva de inventario; ejecutando liberación de stock (y reembolso si aplica). |
| `COMPENSATED` | **Terminal (Compensado)** | `CANCELLED` | Stock liberado idempotentemente en `inventory-service`; Saga cerrada sin inconsistencia. |
| `FAILED` | **Terminal (Fallo)** | `REJECTED` | Fallo previo a la reserva (ej. sin stock) o fallo irrecuperable tras agotar reintentos de compensación. |

### 2.2 Tabla de Transiciones y Propietario

| Estado Origen | Evento / Disparador | Estado Destino | Propietario de la Transición | Acción / Efecto Colateral |
| :--- | :--- | :--- | :--- | :--- |
| *(nuevo)* | `POST /api/orders` válido | `STARTED` | `order-service` | Persiste pedido (`PENDING`), `order_sagas` (`STARTED`) y Outbox `order.created.v1`. |
| `STARTED` | Reserva de stock exitosa (`inventory-service`) | `INVENTORY_RESERVED` | `order-service` | Persiste `INVENTORY_RESERVED`, monto/ítems reales y Outbox `order.inventory.reserved.v1`. |
| `STARTED` | Stock insuficiente o producto inexistente | `FAILED` | `order-service` | Persiste `FAILED` (`orders.status = REJECTED`) y Outbox `order.failed.v1`. Sin compensación. |
| `INVENTORY_RESERVED` | Envío de cobro a `payment-service` | `PAYMENT_PENDING` | `order-service` | Persiste `PAYMENT_PENDING` y Outbox `order.payment.requested.v1`. |
| `PAYMENT_PENDING` | Pago autorizado (`REST 200` o `order.payment.authorized.v1`) | `PAYMENT_AUTHORIZED` | `order-service` (tras respuesta/evento de `payment-service`) | Persiste `PAYMENT_AUTHORIZED` y Outbox `order.payment.authorized.v1`. |
| `PAYMENT_PENDING` | Pago rechazado o timeout (`order.payment.rejected.v1`) | `COMPENSATING` | `order-service` | Persiste `COMPENSATING` y Outbox `order.compensation.requested.v1`; ejecuta `release(orderNumber)`. |
| `PAYMENT_AUTHORIZED` | Envío a preparación (`fulfillment-service`) | `FULFILLMENT_PENDING` | `order-service` | Persiste `FULFILLMENT_PENDING` y Outbox `order.fulfillment.requested.v1`. |
| `FULFILLMENT_PENDING` | Preparación completada (`gRPC OK` o `order.fulfillment.completed.v1`) | `COMPLETED` | `order-service` (tras respuesta/evento de `fulfillment-service`) | Persiste `COMPLETED` (`orders.status = CONFIRMED`) y Outbox `order.completed.v1`. |
| `FULFILLMENT_PENDING` | Fallo de preparación (`gRPC error` o `order.fulfillment.failed.v1`) | `COMPENSATING` | `order-service` | Persiste `COMPENSATING` y Outbox `order.compensation.requested.v1`; libera inventario (y solicita reembolso si pago fue autorizado). |
| `COMPENSATING` | `inventory-service` confirma `release(orderNumber)` | `COMPENSATED` | `order-service` | Persiste `COMPENSATED` (`orders.status = CANCELLED`) y Outbox `order.compensated.v1`. |
| `COMPENSATING` | Error persistente al compensar tras reintentos | `FAILED` | `order-service` | Persiste `FAILED` con `failure_reason` para auditoría/reconciliación. |

---

## 3. Diagrama de Secuencia (Pasos Síncronos y Asíncronos)

```mermaid
sequenceDiagram
    autonumber
    actor Client as Cliente / Gateway
    participant Order as order-service (Java)
    participant DB as orders_db (PostgreSQL)
    participant Inv as inventory-service (Java)
    participant Pay as payment-service (Python)
    participant Ful as fulfillment-service (Go)
    participant MQ as RabbitMQ (sdcc.orders.events)

    Client->>Order: POST /api/orders (X-Correlation-Id, Idempotency-Key)
    Order->>DB: TX1: Insert Order(PENDING) + Saga(STARTED) + Outbox(order.created.v1)
    Order->>Inv: REST POST /api/inventory/reserve (orderNumber, productCode, qty)
    alt Sin stock / Producto no existe
        Inv-->>Order: 409 / 404
        Order->>DB: TX: Saga(FAILED), Order(REJECTED) + Outbox(order.failed.v1)
        Order-->>Client: 409 / 404
    else Stock reservado
        Inv-->>Order: 200 OK (unitPrice, productName)
        Order->>DB: TX: Saga(INVENTORY_RESERVED) + Outbox(order.inventory.reserved.v1)
        Order->>Pay: REST POST /api/payments (orderNumber, amount, correlationId)
        alt Pago rechazado / timeout
            Pay-->>Order: 402 / 422 / Error
            Order->>DB: TX: Saga(COMPENSATING) + Outbox(order.compensation.requested.v1)
            Order->>Inv: REST POST /api/inventory/release (orderNumber)
            Inv-->>Order: 200 OK (liberado idempotente)
            Order->>DB: TX: Saga(COMPENSATED), Order(CANCELLED) + Outbox(order.compensated.v1)
            Order-->>Client: 422 / 200 (Saga COMPENSATED)
        else Pago autorizado
            Pay-->>Order: 200 OK (paymentId, status=AUTHORIZED)
            Pay-)MQ: Publish order.payment.authorized.v1 (eventId, correlationId)
            Order->>DB: TX: Saga(PAYMENT_AUTHORIZED -> FULFILLMENT_PENDING) + Outbox
            Order->>Ful: gRPC PrepareOrder(orderNumber, items, correlationId)
            alt Fallo en preparación
                Ful-->>Order: gRPC Error / FAILED
                Order->>DB: TX: Saga(COMPENSATING) + Outbox(order.compensation.requested.v1)
                Order->>Inv: REST POST /api/inventory/release (orderNumber)
                Inv-->>Order: 200 OK
                Order-)MQ: Publish order.compensated.v1 (reembolso si aplica)
                Order->>DB: TX: Saga(COMPENSATED), Order(CANCELLED)
                Order-->>Client: 502 / 422 (Saga COMPENSATED)
            else Preparación completada
                Ful-->>Order: gRPC OK (fulfillmentId, status=READY)
                Ful-)MQ: Publish order.fulfillment.completed.v1 (eventId, correlationId)
                Order->>DB: TX: Saga(COMPLETED), Order(CONFIRMED) + Outbox(order.completed.v1)
                Order-->>Client: 201 Created (Order CONFIRMED, sagaStatus=COMPLETED)
            end
        end
    end
    Note over Order,MQ: Publicador Outbox lee outbox_events y publica a RabbitMQ.<br/>Consumidores registran eventId en inbox_processed_events (idempotencia).
```

---

## 4. Casos de Uso Descritos

1. **Caso de Éxito (`COMPLETED`)**:
   - `order-service` crea el pedido en `PENDING` y la Saga en `STARTED`.
   - `inventory-service` reserva el stock y devuelve el precio autoritativo. La Saga avanza a `INVENTORY_RESERVED`.
   - `payment-service` autoriza el pago vía REST (`AUTHORIZED`). La Saga avanza a `PAYMENT_AUTHORIZED` y luego `FULFILLMENT_PENDING`.
   - `fulfillment-service` prepara el pedido vía gRPC (`READY`). La Saga alcanza `COMPLETED` y el pedido pasa a `CONFIRMED`.
2. **Caso de Rechazo de Pago (`COMPENSATED`)**:
   - Tras reservar stock (`INVENTORY_RESERVED`), `order-service` invoca a `payment-service` y recibe rechazo (ej. `402 Payment Required` / `REJECTED`) o timeout.
   - `order-service` transiciona la Saga a `COMPENSATING` (con registro en Outbox) e invoca `POST /api/inventory/release` con el `orderNumber`.
   - Confirmada la liberación idempotente en `inventory-service`, la Saga pasa a `COMPENSATED` y el pedido a `CANCELLED`.
3. **Caso de Fallo de Preparación (`COMPENSATED`)**:
   - Tras reservar stock y autorizar el pago (`PAYMENT_AUTHORIZED` -> `FULFILLMENT_PENDING`), `fulfillment-service` falla o rechaza la preparación vía gRPC.
   - `order-service` transiciona a `COMPENSATING`, libera el inventario mediante `inventory-service` (`release(orderNumber)`) y emite `order.compensated.v1` para que `payment-service` registre la anulación/reembolso de forma asíncrona e idempotente.
   - La Saga queda en `COMPENSATED` (`orders.status = CANCELLED`), consultable vía `GET /api/orders/{orderNumber}/saga`.
4. **Caso de Compensación Idempotente ante Reintentos**:
   - Tanto `POST /api/inventory/release` como los consumidores RabbitMQ verifican `orderNumber` / `eventId` antes de mutar estado. Si un reintento repite la liberación o entrega un evento duplicado, no se duplica el descuento/reversión ni falla la Saga.

---

## 5. Contratos entre Servicios

### 5.1 Contrato REST `order-service` (Java) → `payment-service` (Python)

- **URL base en Compose:** `http://payment-service:8084` (DNS interno de Compose; configurable vía `SDCC_PAYMENT_BASE_URL`).
- **Cabeceras obligatorias:**
  - `Content-Type: application/json`
  - `X-Correlation-Id: <correlationId>`
  - `Idempotency-Key: <orderNumber>`

#### `POST /api/payments` — Autorizar pago
- **Request:**
  ```json
  {
    "orderNumber": "ORD-abc123",
    "customerEmail": "juan@example.invalid",
    "amount": 3799.98,
    "currency": "USD",
    "simulateOutcome": "AUTHORIZE"
  }
  ```
  *(El campo opcional `simulateOutcome` puede ser `AUTHORIZE` o `REJECT` para pruebas controladas).*
- **Response `200 OK` (Autorizado):**
  ```json
  {
    "paymentId": "pay-9f8e7d6c",
    "orderNumber": "ORD-abc123",
    "amount": 3799.98,
    "status": "AUTHORIZED",
    "correlationId": "cid-12345",
    "processedAt": "2026-12-07T20:00:00Z"
  }
  ```
- **Response `402 Payment Required` / `422 Unprocessable Entity` (Rechazado):**
  ```json
  {
    "paymentId": "pay-9f8e7d6c",
    "orderNumber": "ORD-abc123",
    "status": "REJECTED",
    "reason": "INSUFFICIENT_FUNDS",
    "correlationId": "cid-12345",
    "processedAt": "2026-12-07T20:00:00Z"
  }
  ```

#### `GET /api/payments/{orderNumber}` — Consultar pago por pedido
- **Response `200 OK`:** mismo esquema de respuesta de pago, o `404 Not Found`.

### 5.2 Contrato gRPC `order-service` (Java) → `fulfillment-service` (Go)

- **Host en Compose/Swarm:** `fulfillment-service:9090`, configurable con
  `sdcc.fulfillment.grpc.host` y `sdcc.fulfillment.grpc.port` (variables
  `SDCC_FULFILLMENT_GRPC_HOST` y `SDCC_FULFILLMENT_GRPC_PORT`); el deadline por llamada se
  configura con `sdcc.fulfillment.grpc.deadline` (`SDCC_FULFILLMENT_GRPC_DEADLINE`, por defecto
  `1500ms`).
- **Archivo `.proto` canónico:** [`docs/api-contracts/proto/fulfillment.proto`](../api-contracts/proto/fulfillment.proto); los archivos de generación de Go y Java se verifican byte a byte contra él.
- **Operaciones unary:**
  - `PrepareOrder(PrepareOrderRequest) returns (PrepareOrderResponse)`
  - `GetPreparationStatus(GetPreparationStatusRequest) returns (PrepareOrderResponse)`
- **Metadatos gRPC:** `x-correlation-id` propagado en cada llamada.
- `order-service` confirma la preparación únicamente con `PREPARATION_STATUS_READY`. Si
  `PrepareOrder` devuelve `UNAVAILABLE` o `DEADLINE_EXCEEDED`, consulta
  `GetPreparationStatus`; solo un `READY` confirmado evita la compensación de la Saga. Un estado
  distinto, una fila no encontrada u otro error mantiene el pedido en la ruta de rechazo y
  compensación.
- El health check gRPC publica `SERVING` mientras se acepta tráfico y `NOT_SERVING` antes de
  `GracefulStop` durante el apagado.

### 5.3 Contrato de Eventos RabbitMQ (Versionados)

- **Exchange:** `sdcc.orders.events` (tipo `topic`, `durable = true`)
- **Dead Letter Exchange (DLX):** `sdcc.orders.dlx` (tipo `topic`, `durable = true`)
- **Cola DLQ:** `orders.dlq` (binding `#`)
- **Envelope JSON estándar (obligatorio en todos los eventos):**
  ```json
  {
    "eventId": "550e8400-e29b-41d4-a716-446655440000",
    "eventType": "order.payment.authorized",
    "eventVersion": "v1",
    "occurredAt": "2026-12-07T20:00:00Z",
    "correlationId": "cid-12345",
    "aggregateId": "ORD-abc123",
    "producer": "payment-service",
    "payload": {
      "orderNumber": "ORD-abc123",
      "paymentId": "pay-9f8e7d6c",
      "status": "AUTHORIZED",
      "amount": 3799.98
    }
  }
  ```

#### Tabla de Routing Keys y Colas

| Routing Key | Productor | Cola(s) Destino | Consumidor |
| :--- | :--- | :--- | :--- |
| `order.created.v1` | `order-service` | `orders.audit.queue` | Auditoría / observabilidad |
| `order.inventory.reserved.v1` | `order-service` | `orders.payment.queue` | `payment-service` |
| `order.payment.requested.v1` | `order-service` | `orders.payment.queue` | `payment-service` |
| `order.payment.authorized.v1` | `payment-service` / `order-service` | `orders.saga.events.queue`, `orders.fulfillment.queue` | `order-service`, `fulfillment-service` |
| `order.payment.rejected.v1` | `payment-service` / `order-service` | `orders.saga.events.queue` | `order-service` |
| `order.fulfillment.requested.v1` | `order-service` | `orders.fulfillment.queue` | `fulfillment-service` |
| `order.fulfillment.completed.v1` | `fulfillment-service` / `order-service` | `orders.saga.events.queue` | `order-service` |
| `order.fulfillment.failed.v1` | `fulfillment-service` / `order-service` | `orders.saga.events.queue` | `order-service` |
| `order.compensation.requested.v1` | `order-service` | `orders.payment.queue` | `payment-service` (reembolso si hubo cobro) |
| `order.compensated.v1` | `order-service` | `orders.audit.queue` | Auditoría / observabilidad |
| `order.completed.v1` | `order-service` | `orders.audit.queue` | Auditoría / observabilidad |
| `order.failed.v1` | `order-service` | `orders.audit.queue` | Auditoría / observabilidad |

---

## 6. Reglas de Idempotencia, Trazabilidad y Persistencia

1. **`eventId`:** UUID v4 único por evento emitido. Todo consumidor debe persistir el `eventId` en su tabla de Inbox (`inbox_processed_events` o equivalente) con restricción `UNIQUE (event_id)` dentro de la misma transacción que procesa el mensaje; si ya existe, descarta el duplicado con `ACK`.
2. **`correlationId`:** Se toma de la cabecera HTTP `X-Correlation-Id` (o se genera en el Gateway/`order-service`), se propaga a `inventory-service`, `payment-service`, `fulfillment-service` (gRPC metadata `x-correlation-id`), RabbitMQ (`correlationId` en envelope y propiedad AMQP) y en todos los logs (`cid=...`).
3. **`timestamps`:** Formato ISO-8601 en UTC (`TIMESTAMP WITH TIME ZONE` en PostgreSQL).
4. **Outbox Transaccional:** `order-service` guarda la mutación de `orders` / `order_sagas` y el registro en `outbox_events` dentro de una única transacción local en `PRIMARY`. `fulfillment-service` guarda la preparación y su `fulfillment_outbox_events` en una única transacción local antes de publicar el resultado; los mensajes se publican con confirmación y pueden reintentarse conservando el mismo `eventId`.
