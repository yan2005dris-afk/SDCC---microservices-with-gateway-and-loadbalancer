# Sistema Distribuido: Microservicios con Descubrimiento Dinámico, Balanceo de Carga y Persistencia Replicada

[![CI - Eureka Server](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-eureka-server.yml/badge.svg)](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-eureka-server.yml)
[![CI - API Gateway](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-api-gateway.yml/badge.svg)](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-api-gateway.yml)
[![CI - Order Service](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-order-service.yml/badge.svg)](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-order-service.yml)
[![CI - Inventory Service](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-inventory-service.yml/badge.svg)](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/actions/workflows/ci-inventory-service.yml)

Proyecto práctico de la asignatura **Aplicaciones Distribuidas (SDCC)** enfocado en diseñar, implementar y validar experimentalmente una arquitectura resiliente y de alta disponibilidad basada en **Spring Boot 3**, **Spring Cloud (Eureka, Gateway, LoadBalancer)**, **PostgreSQL 17 con replicación física por streaming WAL** y orquestación con **Docker Compose**.

---

## 1. Arquitectura del Sistema

El sistema implementa un dominio de comercio electrónico ligero con cuatro servicios de negocio políglotas: `order-service` e `inventory-service` (Java · Spring Boot), `payment-service` (Python · FastAPI) y `fulfillment-service` (Go · gRPC). Cada uno es dueño de su base de datos (**Database-per-Service**). Los servicios Java se descubren vía Eureka; Python y Go se resuelven por los nombres de servicio de Docker Compose (`payment-service`, `fulfillment-service`). El proceso de negocio se coordina con una **Saga orquestada** por `order-service`, apoyada en **RabbitMQ** para eventos asíncronos. Un frontend React (`src/frontend/`, servido por nginx) ofrece el portal de usuario y el panel de monitoreo, y consume todo a través del Gateway.

```text
                    [ Navegador: tienda React + panel de monitoreo ]
                                         │  /api
                                         ▼ :3000 (nginx) → :8080
                             ┌───────────────────────┐
                             │  Spring Cloud Gateway │  (Correlation ID, Circuit Breaker)
                             └───────────┬───────────┘
                                         │
                        ┌────────────────┴────────────────┐
                        ▼                                 ▼
                ┌──────────────┐                 ┌────────────────────┐
                │ eureka-server│                 │ order-service ×2   │
                │ :8761        │◄── registro ────│ Java · orquestador │
                └──────────────┘                 └─────────┬──────────┘
                                                           │ Saga
              ┌──────────────────┬─────────────────────────┼──────────────────┐
              │ REST             │ REST                    │ gRPC             │ eventos
              ▼                  ▼                         ▼                  ▼
      ┌──────────────┐   ┌────────────────┐        ┌──────────────────┐  ┌──────────────┐
      │ inventory-   │   │ payment-       │        │ fulfillment-     │  │  RabbitMQ    │
      │ service      │   │ service (Py)   │        │ service (Go)     │  │ exchange     │
      │ :8082        │   │ FastAPI :8084  │        │ gRPC :9090       │  │ colas + DLQ  │
      └──────┬───────┘   └───────┬────────┘        └──────────────────┘  └──────▲───────┘
             │                   │ publica eventos                             │
             │                   └─────────────────────────────────────────────┘
             │                                                                 ▲
             │                                                     outbox/inbox│
             ▼                                                                 │
  ┌───────────────────────────────────────────────────────────────────────────┴──┐
  │ postgres-primary :5432    orders_db · inventory_db · payments_db · fulfillment_db │
  └───────────────────────────────────┬──────────────────────────────────────────┘
                                      │ WAL streaming
                            ┌─────────┴─────────┐
                            ▼                   ▼
                  ┌──────────────────┐ ┌──────────────────┐
                  │ postgres-replica1│ │ postgres-replica2│
                  │ host :5433       │ │ host :5434       │
                  └──────────────────┘ └──────────────────┘
```

### Componentes y Contenedores

| Componente | Contenedor | Puerto Host (contenedor) | Descripción |
|---|---|---|---|
| **API Gateway** | `api-gateway` | `8080` (`8080`) | Punto de entrada reactivo, Circuit Breaker (Resilience4j) y LoadBalancer. |
| **Frontend** | `frontend` | `3000` (`80`) | Tienda React + panel de monitoreo servidos por nginx; proxy `/api` al Gateway. |
| **Eureka Server** | `eureka-server` | `8761` (`8761`) | Servidor de descubrimiento y registro de microservicios. |
| **Order Service (Instancia 1)** | `order-service-1` | `8081` (`8081`) | Transaccional, enrutamiento `AbstractRoutingDataSource`. |
| **Order Service (Instancia 2)** | `order-service-2` | `8083` (`8081`) | Instancia balanceada; el ID Eureka `order-service-2:8083` es un identificador, no el puerto del contenedor. |
| **Inventory Service** | `inventory-service` | `8082` (`8082`) | Catálogo paginado de productos, reserva de stock atómica y reposición de stock. |
| **Fulfillment Service** | `fulfillment-service` | `9090` (`9090`) | Servicio Go con gRPC (`PrepareOrder`, `GetPreparationStatus`) y `fulfillment_db`. |
| **Payment Service** | `payment-service` | `8084` (`8084`) | Servicio Python (FastAPI): REST de pagos, consumidor/productor RabbitMQ y `payments_db`. |
| **RabbitMQ** | `rabbitmq` | `5672` / `15672` | Broker de eventos (exchange, colas durables, retry y DLQ). |
| **PostgreSQL Primary** | `postgres-primary` | `5435` (`5432`, configurable con `PG_PRIMARY_PORT`) | Nodo maestro para escrituras y emisión de streaming WAL. |
| **PostgreSQL Réplica 1** | `postgres-replica1` | `5433` (`5432`) | Réplica física de solo lectura (`hot_standby = on`). |
| **PostgreSQL Réplica 2** | `postgres-replica2` | `5434` (`5432`) | Réplica física de solo lectura (`hot_standby = on`). |

> **Diagrama Interactivo:** Puedes explorar el diagrama interactivo renderizado con Archify en [docs/architecture/architecture.html](docs/architecture/architecture.html) o el diagrama de persistencia en [docs/architecture/stack-diagram-database.html](docs/architecture/stack-diagram-database.html).

### Ownership de datos y servicios

Cada servicio es autoridad de su propia base de datos; nadie escribe tablas ajenas.

| Servicio | Lenguaje | Puerto | BD propia | Publica | Consume | Expone |
|---|---|---|---|---|---|---|
| `order-service` | Java · Spring Boot | `8081` ×2 | `orders_db` | `order.*` (Outbox) | `order.payment.*`, `order.fulfillment.*` | REST `/api/orders`, `/api/orders/{n}/saga`, monitoreo y SSE |
| `payment-service` | Python · FastAPI | `8084` | `payments_db` | `order.payment.authorized/rejected` | `orders.payment.queue` | REST `/api/payments` |
| `fulfillment-service` | Go | `9090` | `fulfillment_db` | eventos de fulfillment | `orders.fulfillment.queue` | gRPC `PrepareOrder`, `GetPreparationStatus`, HTTP `/healthz` |
| `inventory-service` | Java · Spring Boot | `8082` | `inventory_db` | — | REST de órdenes | REST `/api/inventory` |
| `api-gateway` | Java · Spring Cloud | `8080` | — | — | HTTP | Entrada HTTP |
| `eureka-server` | Java · Spring Cloud | `8761` | — | — | Registro | Descubrimiento Java |
| `frontend` | React · Vite · nginx | `3000` | — | — | REST + SSE del Gateway | Portal de usuario y panel de monitoreo |

### Contratos (resumen; el detalle vive en `docs/`)

- **REST:** `POST /api/orders`, `GET /api/orders/{id}`, `GET /api/orders/{orderNumber}/saga`; inventario en `inventory-service`; pagos en `payment-service` (`POST`/`GET /api/payments`). Ver [API_CONTRACT.md](docs/api-contracts/API_CONTRACT.md).
- **REST de monitoreo:** `GET /api/orders/monitoring/snapshot` (disponibilidad, procesos por estado y colas) y `GET /api/orders/monitoring/correlations/{correlationId}` (transiciones, eventos y reintentos).
- **Streaming (SSE):** `GET /api/orders/monitoring/stream` (global) y `GET /api/orders/{orderNumber}/saga/stream` (por pedido), `text/event-stream` con replay por `Last-Event-ID`.
- **Eventos (RabbitMQ):** exchange `sdcc.orders.events` (topic), exchange de reintentos `sdcc.orders.retry`, DLX `sdcc.orders.dlx`. Colas: `orders.payment.queue`, `orders.fulfillment.queue`, `orders.saga.events.queue`, `orders.audit.queue`, `orders.dlq`. Envelope: `eventId, eventType, eventVersion, occurredAt, correlationId, aggregateId, producer, payload`. Ver [RABBITMQ_TOPOLOGY.md](docs/architecture/RABBITMQ_TOPOLOGY.md).
- **gRPC:** servicio `sdcc.fulfillment.v1.FulfillmentService` (`PrepareOrder`, `GetPreparationStatus`) definido en [src/proto/fulfillment.proto](src/proto/fulfillment.proto).

### Flujo de la Saga

`order-service` es el orquestador (Saga por orquestación); cada paso lo ejecuta su dueño:

```text
POST /api/orders  →  order-service (orquestador)
  1. inventory-service   (REST)  reserva stock
  2. payment-service     (REST)  autoriza / rechaza el pago
  3. fulfillment-service (gRPC)  prepara el pedido

  éxito  → Saga COMPLETED · pedido CONFIRMED
  fallo  → compensación: libera inventario · pedido CANCELLED
  estado → GET /api/orders/{orderNumber}/saga
```

Las transiciones se guardan en `orders_db`; los eventos críticos salen por **Transactional Outbox** (publicados por el dispatcher) y los consumidores usan **Inbox** para deduplicar. Diseño completo en [SAGA_DOMAIN_AND_CONTRACTS.md](docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md).

### Panel de monitoreo y comunicación reactiva (SSE)

`/monitoreo` en el frontend muestra datos reales del sistema:

- **Disponibilidad:** instancias Java vía Eureka, `payment-service` (Python) por `/health`, `fulfillment-service` (Go) por `/healthz` y RabbitMQ por su API de management.
- **Procesos por estado:** pedidos y Sagas agregados desde `orders_db`.
- **Colas:** mensajes pendientes, sin confirmar, consumidores y mensajes en `orders.dlq`.
- **Historial por correlación:** transiciones de la Saga, eventos Outbox/Inbox y reintentos de un proceso concreto.
- **Feed en vivo:** transiciones empujadas al navegador.

**¿Por qué SSE y no WebSocket?** El flujo de estados es unidireccional (servidor → cliente), y `EventSource` reconecta automáticamente reenviando `Last-Event-ID`, que el servidor usa para reproducir lo perdido. WebSocket añadiría un protocolo y reconexión propia sin aportar nada aquí. **Frente a REST**, SSE evita el polling del cliente: el servidor empuja cada cambio. **Frente a RabbitMQ**, el broker es un bus interno entre servicios; el navegador nunca se conecta a él: `order-service` lee el estado persistido (y la API de management para las métricas de colas) y lo expone por el Gateway.

```mermaid
flowchart LR
  subgraph Browser["Navegador"]
    UI["Portal de usuario"]
    PANEL["Panel de monitoreo"]
  end
  subgraph Compose["sdcc-network"]
    NGINX["frontend · nginx :3000"]
    GW["api-gateway :8080"]
    ORD["order-service ×2"]
    INV["inventory-service"]
    PAY["payment-service (Python)"]
    FUL["fulfillment-service (Go)"]
    RAB["RabbitMQ"]
    PG[("PostgreSQL primary")]
    REP[("réplicas de lectura")]
  end
  UI --> NGINX
  PANEL --> NGINX
  NGINX -->|"/api"| GW
  GW --> ORD
  GW --> INV
  ORD -->|"reserva REST"| INV
  ORD -->|"pago REST"| PAY
  ORD -->|"fulfillment gRPC"| FUL
  ORD -->|"Outbox / eventos"| RAB
  ORD -->|"escrituras"| PG
  PG -.->|"WAL"| REP
  ORD -.->|"SSE · transiciones"| GW
  GW -.->|"SSE"| NGINX
  NGINX -.->|"SSE"| PANEL
```

Cada transición se persiste en `order_saga_transitions` dentro de la misma transacción que el estado de la Saga. Un poller del servidor (1 s) lee las filas nuevas del primario y las reparte entre las conexiones SSE abiertas, así que una conexión atendida por `order-service-1` recibe transiciones escritas por `order-service-2`. Al reconectar, el navegador reenvía el último `id` recibido y el servidor reproduce desde ahí; la UI vuelve a sincronizar además el estado persistido por REST. El diseño completo está en el [PDD de la adenda](pdd/progress/adenda-monitoreo-sse.md).

### API de Pedidos (vía Gateway `:8080`, sin autenticación)

| Método y ruta | Descripción | Nodo de BD | Respuesta |
|---|---|---|---|
| `POST /api/orders` | Crea un pedido. Body `{customerName, customerEmail, productCode, quantity}`; el precio lo fija inventario (un `unitPrice` enviado se ignora). Llama a `inventory-service` por nombre lógico para reservar stock. Cabecera opcional `Idempotency-Key`. | `PRIMARY` | `201` creado · `200` si se repite la misma `Idempotency-Key` · `400` sin stock · `422` producto inexistente · `503` inventario no disponible |
| `GET /api/orders` | Lista pedidos (lectura ordinaria). | Réplica (round-robin) | `200` · `503` si no hay ningún nodo de lectura |
| `GET /api/orders/{id}` | Detalle de un pedido. Con `X-Consistency: critical` se lee del primario (*read-your-writes*). | Réplica o `PRIMARY` | `200` · `404` si no existe |
| `GET /api/orders/{orderNumber}/saga` | Estado persistido de la Saga: `status`, `currentStep`, `terminal`, `failureReason`. | `PRIMARY` | `200` · `404` |
| `GET /api/orders/monitoring/snapshot` | Disponibilidad de Java/Python/Go/RabbitMQ, procesos por estado y colas pendientes/DLQ. | `PRIMARY` | `200` |
| `GET /api/orders/monitoring/correlations/{correlationId}` | Historial de un proceso: transiciones, eventos Outbox/Inbox, reintentos y DLQ. | `PRIMARY` | `200` (`found: false` si no existe) |
| `GET /api/orders/monitoring/stream` | Stream SSE global de transiciones (`text/event-stream`); replay por `Last-Event-ID`. | `PRIMARY` | `200` · stream |
| `GET /api/orders/{orderNumber}/saga/stream` | Stream SSE de un pedido; emite `end` al llegar a estado terminal. | `PRIMARY` | `200` · stream |

Cabeceras de respuesta útiles para las pruebas:

- `X-Instance-Id`: instancia de `order-service` que atendió (`order-service-1:8081` / `order-service-2:8083`).
- `X-Database-Node`: nodo de BD usado (`PRIMARY`, `REPLICA_1`, `REPLICA_2`).
- `X-Replication-Lag-Ms`: lag medido de la réplica, cuando la lectura se sirvió desde una.
- `X-Correlation-Id`: si se envía en la petición, aparece en los logs de Gateway, Orders e Inventory.

### API de Inventario (sin autenticación)

> **Ninguno de estos endpoints requiere autenticación ni credenciales.** Es una herramienta interna del
> proyecto y así se declara en la invariante "sin autenticación" del plan de implementación. El
> endpoint de reposición escribe stock real, por lo que su exposición debe limitarse a la red interna
> del clúster (no publicarlo directamente en Internet).

| Método y ruta | Descripción | Respuesta |
|---|---|---|
| `GET /api/inventory?page=0&size=20` | Catálogo paginado de productos. `size` máximo 100 (se trunca a 100 si se pide más), orden por defecto `productCode ASC`; un `sort` con una propiedad desconocida se descarta. | `{ content, totalElements, totalPages, currentPage, size }` |
| `GET /api/inventory/{productCode}` | Detalle de un producto por código. | `200` con el producto · `404` si no existe |
| `POST /api/inventory/reserve` | Reserva stock para un pedido (idempotente por `orderNumber`). | `200` con el resultado de la reserva · `400` si no hay stock |
| `POST /api/inventory/release` | Devuelve el stock de una reserva (idempotente). | `200` con el resultado de la liberación |
| `PUT /api/inventory/{productCode}/stock` | **Reposición atómica.** Body `{"quantity": 25}` (`quantity` > 0). Incrementa el stock y registra un movimiento `RESTOCK` en la **misma transacción**. | `200` con `{ productCode, quantity, stock, message }` · `400` si `quantity` falta o no es positivo · `404` si el producto no existe |

El tope de items por página del catálogo es configurable con la propiedad
`inventory.pagination.max-page-size` (variable de entorno `INVENTORY_MAX_PAGE_SIZE`, valor por
defecto `100`).

---

## 2. Tecnologías y Librerías

- **Java:** 21 LTS (Eclipse Temurin)
- **Framework:** Spring Boot 3.4.3
- **Ecosistema Cloud:** Spring Cloud 2024.0.0
  - `spring-cloud-starter-netflix-eureka-server` / `eureka-client`
  - `spring-cloud-starter-gateway`
  - `spring-cloud-starter-loadbalancer`
  - `spring-cloud-starter-circuitbreaker-reactor-resilience4j`
- **Persistencia:** Spring Data JPA, Hibernate, HikariCP
- **Base de Datos:** PostgreSQL 17 con streaming físico WAL
- **Orquestación:** Docker & Docker Compose
- **Calidad & CI:** Spotless (Google Java Format), Checkstyle, GitHub Actions

---

## 3. Persistencia Replicada y Enrutamiento Inteligente

Para cumplir con la restricción de que `@Transactional(readOnly = true)` no balancea por sí solo, `order-service` implementa:

1. **`DynamicRoutingDataSource` (extiende `AbstractRoutingDataSource`):**
   - Inyecta un mapa con tres fuentes de datos: `PRIMARY`, `REPLICA_1` y `REPLICA_2`.
   - Utiliza `LazyConnectionDataSourceProxy` para aplazar la adquisición de la conexión física hasta que se determine si la transacción es de escritura o lectura.
2. **`HealthAwareReplicaSelector` + `RoutedReadExecutor`:**
   - Distribuyen las lecturas ordinarias (`GET /api/orders`) en **Round-Robin** entre las réplicas aptas (cada instancia de `order-service` lleva su propio contador).
   - Si una lectura falla por conexión, la réplica se marca `DOWN`, sale de la rotación y la misma lectura se reintenta en la otra réplica (P06). Si no queda ninguna réplica apta, la lectura se sirve desde el primario (`sdcc.datasource.read.fallback-to-primary`, variable `SDCC_READ_FALLBACK_TO_PRIMARY`, activo por defecto).
   - Cuenta con sondeos activos que consideran apta una réplica solo si está en recuperación, el receptor WAL está en `streaming` y el lag medido es conocido y no supera el umbral configurado (5 s por defecto). Un fallo la saca de rotación; vuelve tras dos sondeos sanos consecutivos (P06/P08).
3. **Consistencia de Lectura Crítica (P07):**
   - Si la petición incluye la cabecera `X-Consistency: critical`, la consulta se enruta directamente al nodo `PRIMARY`, evitando inconsistencias derivadas del *replication lag* tras crear un registro.

---

## 4. Instalación y Ejecución

### Prerrequisitos
- [Docker](https://docs.docker.com/engine/install/) 24+
- [Docker Compose](https://docs.docker.com/compose/install/) v2+
- Git

### Paso 1: Clonar el Repositorio
```bash
git clone https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer.git
cd SDCC---microservices-with-gateway-and-loadbalancer
git checkout develop
```

### Paso 2: Preparar configuración local
```bash
test -e .env || cp .env.example .env
```
`.env.example` contiene valores ficticios para pruebas locales. Si modificas `.env`, no lo publiques ni lo agregues al repositorio.

### Paso 3: Levantar el Clúster y esperar salud
```bash
docker compose up -d --build --wait --wait-timeout 300
```

Puertos publicados en el host:

| Servicio | Puerto host |
|---|---|
| API Gateway | `8080` |
| Eureka | `8761` |
| order-service-1 / 2 | `8081` / `8083` |
| inventory-service | `8082` |
| payment-service | `8084` |
| auth-service | `8085` |
| fulfillment-service (gRPC) | `9090` |
| RabbitMQ (AMQP / UI) | `5672` / `15672` |
| PostgreSQL primario / réplicas | `5435` / `5433` / `5434` |
| Frontend (tienda React) | `3000` |

### Paso 4: Verificar contenedores, semillas y replicación
```bash
docker compose ps
docker compose exec -T postgres-primary sh -lc 'psql -U "$POSTGRES_USER" -d inventory_db -c "SELECT product_code, stock, reserved_stock FROM inventory_products ORDER BY product_code;"'
docker compose exec -T postgres-primary sh -lc 'psql -U "$POSTGRES_USER" -d postgres -c "SELECT application_name, state, sync_state FROM pg_stat_replication ORDER BY application_name;"'
```
Espera a que los servicios con healthcheck estén `healthy`. La consulta de inventario muestra los productos de semilla; la consulta del primario debe mostrar las dos réplicas en `streaming` (replicación asíncrona). No interpretes `Up` por sí solo como disponibilidad funcional.

Si ya tenías el volumen de PostgreSQL creado, `02-init-schemas.sql` no vuelve a ejecutarse: crea a mano las bases nuevas antes de levantar el servicio que las usa. Para `auth_db`:

```bash
docker compose exec -T postgres-primary sh -lc 'psql -U "$POSTGRES_USER" -d postgres -c "CREATE DATABASE auth_db;"'
```

### Datos de prueba

El primario carga esta semilla en `inventory_db` al crearse el volumen (`docker/postgres/02-init-schemas.sql`):

| Código | Producto | Stock inicial | Precio |
|---|---|---|---|
| `PROD-001` | Laptop Dell XPS 15 | 50 | 1899.99 |
| `PROD-002` | Monitor UltraWide 34" | 30 | 499.50 |
| `PROD-003` | Teclado Mecánico RGB | 100 | 89.90 |
| `PROD-004` | Mouse Ergonómico Inalámbrico | 75 | 59.99 |
| `PROD-005` | Auriculares Noise Cancelling | 40 | 199.00 |

Ejemplos listos para copiar (los datos de cliente son ficticios):

```bash
# Pedido válido (201, X-Database-Node: PRIMARY)
curl -i -X POST http://localhost:8080/api/orders \
  -H 'Content-Type: application/json' -H 'X-Correlation-Id: demo-order-01' \
  -d '{"customerName":"Cliente Demo","customerEmail":"demo@example.invalid","productCode":"PROD-001","quantity":2}'

# Pedido sin stock (400)
curl -i -X POST http://localhost:8080/api/orders \
  -H 'Content-Type: application/json' \
  -d '{"customerName":"Cliente Demo","customerEmail":"demo@example.invalid","productCode":"PROD-001","quantity":9999}'

# Lectura ordinaria (réplica) y lectura crítica (primario) del pedido creado
curl -i http://localhost:8080/api/orders
curl -i -H 'X-Consistency: critical' http://localhost:8080/api/orders/<id>
```

Las mismas operaciones están en la colección [Bruno](tests/bruno/collection) y en [tests/http/api-tests.http](tests/http/api-tests.http).

### Paso 5: Visualizar Logs
```bash
# Ver logs de todo el clúster
docker compose logs -f

# Ver logs de un servicio en particular
docker compose logs -f api-gateway
docker compose logs -f order-service-1
```

### Flujo exitoso de saga (P01-saga)

> No confundir con el P01 legado "Descubrimiento Dinámico" de §5.

```bash
# 1) Crear un pedido con correlación
curl -i -X POST http://localhost:8080/api/orders \
  -H 'Content-Type: application/json' -H 'X-Correlation-Id: p01-demo' \
  -d '{"customerName":"Cliente Demo","customerEmail":"demo@example.invalid","productCode":"PROD-001","quantity":1}'

# 2) Consultar el estado de la Saga (usar el orderNumber devuelto)
curl -s http://localhost:8080/api/orders/<orderNumber>/saga

# 3) O el script automatizado (crea, sondea, verifica logs y DLQ)
sh scripts/e2e/p01-saga-happy-path.sh
```

Salida esperada del script: `PASS  orderNumber=...  cid=...`. La evidencia de una corrida real está en
[`docs/evidencias/P01-saga-happy-path.log`](docs/evidencias/P01-saga-happy-path.log).

### Seguir un proceso en los logs

```bash
# Todas las líneas de una operación por su correlationId
docker compose logs -f --no-color order-service-1 order-service-2 payment-service fulfillment-service | grep "cid=<id>"

# Por evento
docker compose logs --since 5m | grep "eventId=<id>"
```

### Comandos RabbitMQ

```bash
docker compose exec rabbitmq rabbitmqctl list_queues name messages consumers
docker compose exec rabbitmq rabbitmqctl list_exchanges name
docker compose exec rabbitmq rabbitmqctl list_bindings
```

UI de management: `http://localhost:15672` (credenciales de `.env`). El contenedor incluye `rabbitmqadmin`
(`docker compose exec rabbitmq rabbitmqadmin ...`). Para inspeccionar la DLQ sin borrarla:

```bash
curl -u "$RABBITMQ_USER:$RABBITMQ_PASSWORD" -H 'content-type: application/json' \
  -X POST 'http://localhost:15672/api/queues/%2F/orders.dlq/get' \
  -d '{"count":5,"ackmode":"ack_requeue_true","encoding":"auto"}'
```

### Comandos gRPC

Requiere [`grpcurl`](https://github.com/fullstorydev/grpcurl) instalado en el host.

```bash
grpcurl -plaintext localhost:9090 list
grpcurl -plaintext localhost:9090 describe sdcc.fulfillment.v1.FulfillmentService
grpcurl -plaintext -d '{"orderNumber":"<n>","correlationId":"cid-1"}' \
  localhost:9090 sdcc.fulfillment.v1.FulfillmentService/GetPreparationStatus
```

### Apagar o recuperar componentes sin borrar datos
Para detener el stack local y conservar los volúmenes, usa `docker compose stop`. **No uses `docker compose down -v`**. Después de una prueba de fallo, restaura cualquier componente detenido y comprueba su salud antes de continuar:
```bash
docker start order-service-1
docker start postgres-replica1
docker compose ps
```
El healthcheck del contenedor réplica confirma `pg_is_in_recovery()`. El reingreso al balanceador de `order-service` exige además receptor WAL `streaming`, lag conocido dentro del límite y dos sondeos sanos consecutivos; verifica lecturas con `X-Database-Node` y, en el primario, el estado `streaming` de `pg_stat_replication`.

### Recuperación de servicios y mensajería

- **Parar/arrancar `payment-service` o `fulfillment-service`:** los mensajes pendientes quedan en sus colas durables y se procesan al volver; el pedido puede completarse o reintentarse.
- **Reiniciar RabbitMQ:** las colas son durables y el Outbox reenvía los eventos aún no confirmados, así que no se pierden transiciones.
- **Mensajes en `orders.dlq`:** son fallos no recuperables o agotados. Diagnostica con las cabeceras (`x-last-error`) antes de reencolar; inspecciona con el comando de §4.
- **`docker compose down`** conserva volúmenes; **`down -v`** los borra y fuerza la reinserción de esquemas y semillas en el próximo arranque.

### Frontend (tienda React)
La tienda web vive en `src/frontend/` (React + Vite + TypeScript + Tailwind) y nginx la sirve en `http://localhost:3000`: reenvía `/api` al `api-gateway:8080` dentro de la red de Compose (sin CORS). Cubre catálogo, carrito, checkout, historial de pedidos y el estado de la Saga (`/pedidos/:id`). Para desarrollo local: `cd src/frontend && npm install && npm run dev` (proxy a `localhost:8080`). Detalles en [src/frontend/README.md](src/frontend/README.md).

### Alternativa: Despliegue en Modo Clúster (Docker Swarm)
Si deseas desplegar todo el clúster con alta disponibilidad, red overlay y escalado dinámico en **Docker Swarm**, dispones de los archivos listos en `deploy/`:
```bash
# 1. Construir las imágenes locales para Swarm
./deploy/build-images.sh

# 2. Inicializar Swarm y desplegar el stack
./deploy/deploy-swarm.sh

# 3. Monitorear servicios y réplicas
docker stack services sdcc
docker stack ps sdcc
```
Consulta la guía completa en [deploy/README.md](deploy/README.md).

---

## 5. Pruebas Experimentales Obligatorias (P01 a P15)

El proyecto incluye suites listas para ejecutar en [tests/http/api-tests.http](tests/http/api-tests.http), la colección para [Bruno](tests/bruno/collection), scripts en `scripts/experiments/` y evidencias de la adenda en `scripts/e2e/`.

| ID | Prueba Experimental | Cómo Verificar / Procedimiento | Resultado Demostrable |
|---|---|---|---|
| **P01** | Descubrimiento Dinámico | `curl -H "Accept: application/json" http://localhost:8761/eureka/apps` o abrir `http://localhost:8761`. | Se observan `API-GATEWAY`, `ORDER-SERVICE` (2 instancias) e `INVENTORY-SERVICE` en estado `UP`. |
| **P02** | Balanceo HTTP (100 reqs) | Confirma ambas instancias `UP` en Eureka y una respuesta HTTP 200 desde cada una a través del Gateway; `UP` por sí solo no confirma que la lista del Gateway se haya propagado. Si hay 503, registra la ventana de arranque y espera la respuesta de ambas antes de medir. Ejecuta `bash scripts/experiments/test-p02-loadbalance.sh`. | El script registra cada código HTTP, instancia, nodo y error; evalúa la distribución observada de las 100 respuestas, sin asumir un reparto exacto. |
| **P03** | Fallo de Instancia | `bash scripts/experiments/test-p03-instance-failover.sh`: tráfico antes, durante y después de `docker stop order-service-1`, y tiempo hasta que la instancia vuelve a responder. | Se registran cantidad, códigos HTTP e instancia de cada solicitud durante el fallo y tras restaurar; no se presupone éxito del 100% sin medirlo. |
| **P04** | Comunicación Inter-Servicios | Enviar `POST http://localhost:8080/api/orders` con un producto de inventario. | `order-service` invoca a `http://inventory-service/api/inventory/reserve` vía Eureka para validar stock antes de crear. |
| **P05** | Enrutamiento de BD | Crear un pedido y hacer varios `GET /api/orders`; registra cabeceras. | Comprueba `PRIMARY` en la escritura y mide los nodos devueltos en las lecturas; no presupone alternancia por petición. |
| **P06** | Fallo de Réplica | `bash scripts/experiments/test-p06-replica-failover.sh`: lecturas antes e inmediatamente después de `docker stop postgres-replica1`, logs del selector (`db.route`, `replica.state`) y restauración. | Registra respuestas, cabeceras y errores durante el fallo; la réplica restante debe ser la única elegible cuando se detecte la caída. |
| **P07** | Consistencia de Lectura | Usa el ID devuelto por el `POST`: `GET /api/orders/{id}` con `X-Consistency: critical`. | Comprueba que la petición devuelve el mismo pedido con `X-Database-Node: PRIMARY`; no afirma garantías más amplias que lo observado. |
| **P08** | Recuperación de Réplica | `docker start postgres-replica1`; mide hasta salud, WAL `streaming` y reincorporación a lecturas. | Registra el tiempo medido y las cabeceras tras reingreso; la salud Compose por sí sola no prueba que la réplica esté en rotación. |
| **P09** | gRPC fulfillment + idempotencia | `cd src/fulfillment-service && go test ./...` y `grpcurl` contra `:9090`: `PrepareOrder` dos veces con el mismo pedido + `GetPreparationStatus`. | El reintento devuelve el mismo `fulfillment_id`; la fila existe en `fulfillment_db`; contratos Pact V4 en verde. |
| **P10** | Caída y recuperación de fulfillment-service | `docker compose stop fulfillment-service`; llamada gRPC con deadline; `docker compose start fulfillment-service`; `grpc.health.v1.Health/Check`. | `UNAVAILABLE`/deadline sin falso éxito; al volver, health `SERVING` y nueva orden confirmada. |
| **P11** | Iniciar un proceso desde la interfaz | `cd scripts/e2e && npm run p11` con el stack arriba. | Pedido creado desde la UI, visible en el historial, Saga `COMPLETED` y stock descontado. Evidencia: `docs/evidencias/P11-ui-create-order.log` + capturas. |
| **P12** | Cambios de estado automáticos por SSE | `npm run p12`. | Las transiciones `STARTED → … → COMPLETED` llegan por SSE al cliente conectado, sin polling del navegador. |
| **P13** | Tres solicitudes concurrentes sobre stock limitado | `npm run p13`. | Con stock 2 y tres pedidos simultáneos de 2 unidades: 1 creado, 2 rechazados, stock final 0, una sola reserva y ningún stock negativo. |
| **P14** | Interrumpir y restablecer la conexión del frontend | `npm run p14`. | La UI muestra «Reconectando»; un pedido creado mientras tanto aparece al reconectar por replay de `Last-Event-ID`, sin huecos. |
| **P15** | Detener un servicio durante operaciones simultáneas | `npm run p15`. | Panel: `payment-service` `DOWN`; las Sagas en curso terminan `COMPENSATED`; stock restaurado; tras reiniciar, panel `UP` y pedido nuevo `COMPLETED`. |

Las pruebas P11–P15 usan el stack real (API del Gateway, SSE y Docker). Una vez: `cd scripts/e2e && npm install`; luego `npm run p11` … `npm run p15`. Cada script escribe su log en `docs/evidencias/` y sus capturas en `docs/evidencias/screenshots/`.

---

## 6. Documentación Adicional

- 📄 [PRD — Product Requirements Document](docs/prd/PRD.md)
- 📄 [TRD — Technical Requirements Document](docs/trd/TRD.md)
- 📄 [Contratos de API REST (OpenAPI / HTTP)](docs/api-contracts/API_CONTRACT.md)
- 📄 [Arquitectura de Base de Datos y Modelo ERD](docs/database/DATABASE_SCHEMA.md)
- 📄 [Guía de Replicación Física WAL PostgreSQL 17](docs/database/REPLICACION_POSTGRESQL_GUIA.md)
- 📄 [Protocolo Detallado de Pruebas P01-P08](docs/plan/TEST_PLAN_P01_P08.md)
- 📕 [Informe de pruebas P01-P08 (PDF entregable)](Entregables/pdf/informe.pdf)
- 📄 [Informe experimental P01-P08 y evidencias](docs/plan/INFORME_P01_P08.md) · [índice de evidencias](docs/evidencias/README.md)
- 📄 [Contratos y diseño de la Saga](docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md)
- 📄 [Topología RabbitMQ (exchange, colas, retry, DLQ)](docs/architecture/RABBITMQ_TOPOLOGY.md)
- 📄 [Contrato gRPC de fulfillment](src/proto/fulfillment.proto)
- 📄 [Servicio de pagos Python (README)](src/payment-service/README.md)
- 🧪 [Scripts de evidencia P11–P15 (adenda)](scripts/e2e/README.md)
- 🎬 [Guion del video demostrativo](docs/plan/GUION_VIDEO.md)

### App móvil Flutter (SDCC Móvil)

La app Android offline-first del reto *Beyond the Browser* vive en
`src/mobile/`. Su documentación (instalación, APK, arquitectura, estrategia
offline y pruebas P01–P10) está en
[`src/mobile/README.md`](src/mobile/README.md).

- 📱 **APK pública:** [descargar `sdcc-ecommerce.apk`](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/releases/latest/download/sdcc-ecommerce.apk)
  ([release `mobile-v1.1.0`](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/releases/tag/mobile-v1.1.0))
- 🌐 **Backend público:** `https://ecommerce-api.alissonreyes.me` (API Gateway
  publicado con Cloudflare Tunnel).

---

## 7. Video Demostrativo

- **Enlace al Video:** [https://youtu.be/Hf0oJhigeFc](https://youtu.be/Hf0oJhigeFc)
- **Duración:** 3 a 5 minutos
- **Guion y lista de tomas:** [docs/plan/GUION_VIDEO.md](docs/plan/GUION_VIDEO.md)
- **Contenido del Video:**
  1. Presentación de la arquitectura.
  2. Registro dinámico en Eureka Dashboard.
  3. Demostración de balanceo entre instancias (P02).
  4. Comunicación inter-servicio y validación de stock (P04).
  5. Escritura en Primary y lecturas balanceadas en Réplicas (P05).
  6. Simulación en vivo de fallo de instancia (P03) y fallo de réplica (P06/P08).
  7. Conclusiones y límites del sistema.

> **Adenda técnica (pendiente de regrabación):** la nueva demostración incluye el portal de usuario y el panel de monitoreo, una operación concurrente (P13), la reconexión del stream SSE (P14) y la caída de `payment-service` con compensación y recuperación (P15). El guion actualizado está en [docs/plan/GUION_VIDEO.md](docs/plan/GUION_VIDEO.md).

---

## 8. Autoría y Equipo de Trabajo

Proyecto desarrollado para la asignatura de **Aplicaciones Distribuidas (SDCC)**:

- **Yandris Rivera Torres** (`yan.2005dris@gmail.com`)
- **Gino Bermúdez**
- **Alisson Reyes**
- **Andy Alejandro**

- **Repositorio:** [SDCC---microservices-with-gateway-and-loadbalancer](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer)
- **Licencia:** MIT
