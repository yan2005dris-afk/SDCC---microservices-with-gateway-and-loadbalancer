# Plan PDD: Adenda técnica — monitoreo real, SSE y pruebas P11–P15

Status: review

## Objetivo

Cerrar los requisitos de la ADENDA TÉCNICA que aún no están cubiertos: un
panel de monitoreo alimentado por servicios reales, comunicación reactiva
(SSE) con reconexión y sincronización, escenarios de concurrencia y caída de
servicio, y las evidencias P11–P15 junto con la documentación de entrega.
El portal de usuario, el frontend en `src/frontend/` y su despliegue en
Compose ya cumplen y se reutilizan tal cual.

## Diagnóstico de partida

| Requisito | Estado hoy |
|---|---|
| Portal de usuario (operar, historial, estados, persistencia) | Cumplido (PDD `frontend-tienda-react`) |
| Panel de monitoreo con datos reales | No existe |
| SSE/WebSocket con reconexión | No existe; el detalle de pedido hace polling cada 3 s |
| Concurrencia sobre recurso limitado | La reserva atómica existe en inventory-service, pero no está demostrada |
| Caída de servicio observada desde ambas interfaces | El circuit breaker existe, pero no está demostrado |
| P11–P15 | P11 verificado informalmente; P12–P15 pendientes |
| Frontend en repo + Compose | Cumplido |
| Diagrama, README, tabla P01–P15, PDF y video | README parcial; faltan el resto |

## Decisiones de diseño

D1. **SSE en lugar de WebSocket.** El flujo de estados es unidireccional
(servidor → cliente), SSE es texto plano sobre HTTP y `EventSource` reconecta
solo, enviando además `Last-Event-ID`, que es exactamente lo que pide el
requisito de reconexión. WebSocket añadiría un protocolo y una gestión de
reconexión propia sin aportar nada a este caso. Se documenta la diferencia
frente a REST (petición/respuesta, sin push) y frente a RabbitMQ (bus interno
entre servicios, no consumible por el navegador).

D2. **Fuente de verdad persistida.** Cada transición de Saga se guarda en
`order_saga_transitions` dentro de la misma transacción que `order_sagas` y su
Outbox. El fanout SSE lee esa tabla en el primario; así una conexión abierta en
una instancia recibe transiciones escritas por la otra, y el replay por
`Last-Event-ID` no pierde eventos. Las lecturas de monitoreo van al primario a
propósito: en tiempo real la réplica puede ir retrasada.

D3. **Monitoreo desde order-service.** Es el servicio Java que ya tiene acceso
a `orders_db`, credenciales de RabbitMQ, cliente Eureka, cliente HTTP de pago y
cliente gRPC de fulfillment. Los endpoints cuelgan de `/api/orders/monitoring/**`
y salen por el gateway existente; no se añade un servicio nuevo.

D4. **Disponibilidad real, comprobación independiente.** Eureka para los
servicios Java (estado registrado por instancia), `GET /health` de
payment-service (Python), un nuevo `GET /healthz` HTTP en fulfillment-service
(Go) y la API de management de RabbitMQ. Cada comprobación tiene su timeout y
su estado (`UP`/`DOWN`/`UNKNOWN` con motivo); una caída no tumba el snapshot.

D5. **El navegador solo habla con el gateway.** El frontend consume
`/api/...` por nginx → gateway. Nunca se expone RabbitMQ, PostgreSQL ni los
puertos internos de los servicios al navegador.

D6. **Sin dependencias nuevas en el frontend.** `EventSource` es nativo del
navegador; el carrito sigue con Context + `localStorage`.

## Alcance por capa

### 1. Backend order-service (Java)

- **Persistencia de transiciones.** Nueva entidad `OrderSagaTransition`
  (`id`, `orderNumber`, `correlationId`, `status`, `currentStep`,
  `failureReason`, `createdAt`) y repositorio con consultas por `id` creciente,
  por pedido y por correlación. `SagaPersistenceService` inserta la fila en la
  misma transacción local que ya actualiza `order_sagas` y el Outbox.
  - Esquema en `docker/postgres/02-init-schemas.sql` para instalaciones nuevas
    e índice por `correlation_id` y `order_number`.
  - `ddl-auto: update` cubre volúmenes ya existentes.
- **Snapshot de monitoreo** (`GET /api/orders/monitoring/snapshot`):
  - `services`: lista de instancias Java con estado Eureka; payment (HTTP),
    fulfillment (HTTP), RabbitMQ (management) con `status`, `latencyMs`,
    `detail` y `checkedAt`.
  - `processes`: pedidos por estado y Sagas por estado (agregados SQL).
  - `queues`: por cola `messagesReady`, `messagesUnacknowledged`,
    `consumers`, más totales `pending` y `dlq`.
  - Comprobaciones en paralelo con timeouts cortos (connect 500 ms, read 1 s);
    el endpoint nunca devuelve 500 por una dependencia caída.
- **Historial por correlación**
  (`GET /api/orders/monitoring/correlations/{correlationId}`):
  - Saga y pedido actuales, transiciones ordenadas, eventos Outbox (tipo,
    estado, `retryCount`, fechas) y eventos Inbox procesados.
  - Mensajes de `orders.dlq` cuyo `correlation_id` coincida (lectura
    `ack_requeue_true` por la API de management, sin consumirlos).
- **SSE**:
  - `GET /api/orders/monitoring/stream` (global) y
    `GET /api/orders/{orderNumber}/saga/stream` (por pedido), `text/event-stream`.
  - Cabeceras `Cache-Control: no-cache` y `X-Accel-Buffering: no`.
  - Al conectar: si llega `Last-Event-ID`, replay de transiciones posteriores;
    si no, evento `snapshot` con agregados y último id. Luego eventos
    `saga-transition` con `id` = id de la transición.
  - Un poller programado (1 s) lee transiciones nuevas del primario y hace
    fanout a los emisores; registro y replay son atómicos bajo el mismo lock
    para no perder ni duplicar. Heartbeat cada 15 s. En el stream por pedido,
    al llegar a estado terminal se envía `end` y se cierra; el cliente cierra
    el `EventSource`.
  - Limpieza de emisores en `onCompletion`/`onTimeout`/`onError`.

### 2. fulfillment-service (Go)

- Servidor HTTP mínimo en `HEALTH_HTTP_ADDR` (por defecto `:9091`) con
  `GET /healthz` → `200 {"status":"ok"}` mientras el proceso sirve, y apagado
  ordenado junto al gRPC. Es una comprobación real de disponibilidad para el
  panel, sin publicar el puerto en el host.

### 3. Gateway y nginx

- `api-gateway/application.yml`: ruta dedicada para los dos paths SSE, **sin**
  CircuitBreaker ni Retry (el TimeLimiter de 6 s cortaría la conexión larga),
  declarada antes de la ruta general `/api/orders/**`.
- `src/frontend/nginx.conf`: `proxy_buffering off` y timeouts largos para
  `/api/`, de modo que el stream atraviese nginx sin acumularse.

### 4. Frontend (React)

- Tipos y funciones nuevas en `api/client.ts` para snapshot y correlación.
- Hook `useEventStream` (EventSource, estados `connecting/open/reconnecting/
  closed`, manejo de `onerror`, `Last-Event-ID` implícito y re-sincronización
  REST al reconectar).
- Página `/monitoreo`:
  - Tarjetas de disponibilidad por servicio con estado y latencia.
  - Procesos por estado (pedidos y Sagas).
  - Tabla de colas con pendientes y DLQ resaltados.
  - Feed de transiciones en vivo (SSE) con indicador de conexión.
  - Buscador de `correlationId` con línea de tiempo, eventos y reintentos.
- Detalle de pedido: se sustituye el polling por el stream SSE del pedido,
  con badge de conexión, re-sincronización por REST al abrir/reconectar y
  refresco manual como respaldo.
- Enlace «Monitoreo» en el header.

### 5. Pruebas y evidencias

Scripts reproducibles en `scripts/e2e/` (Node + Playwright disponible en el
entorno; el frontend no gana dependencias de runtime) y salidas en
`docs/evidencias/`:

- **P11** `p11-ui-create-order.mjs`: crea un pedido desde la UI y verifica
  efectos reales (pedido en historial, Saga `COMPLETED`, stock descontado).
- **P12** `p12-sse-live-updates.mjs`: con el panel abierto, crea pedidos y
  comprueba que las transiciones aparecen sin recargar la página.
- **P13** `p13-concurrent-stock.mjs`: deja el stock en 2 mediante reservas
  reales, lanza 3 pedidos concurrentes de 2 unidades y verifica exactamente
  un éxito, dos rechazos coherentes, stock final 0, `reserved_stock` coherente,
  sin movimientos duplicados ni reservas huérfanas.
- **P14** `p14-sse-reconnect.mjs`: corta la conexión del navegador (offline),
  genera transiciones mientras está caída y al reconectar verifica el replay
  por `Last-Event-ID` sin huecos frente a lo persistido.
- **P15** `p15-service-outage.mjs`: con operaciones en curso detiene
  payment-service; desde el panel se ve `DOWN` y las Sagas pasan por
  `PAYMENT_PENDING → COMPENSATING → COMPENSATED`; el stock vuelve; al
  reiniciar, el panel vuelve a `UP` y un pedido nuevo termina `COMPLETED`.

Cada script deja log y capturas fechadas, y falla con exit code ≠ 0 si la
aserción no se cumple.

### 6. Documentación

- `README.md`: sección de monitoreo/SSE, justificación del mecanismo, tabla
  P01–P15 y variables nuevas.
- `docs/architecture/distribuidos-architecture.json` + diagrama Mermaid en el
  README con frontend, panel, stream SSE y lectura de RabbitMQ management.
  Se regenera el HTML con `archify` si el toolchain está disponible.
- `docs/evidencias/README.md`: entradas de P11–P15.
- `Entregables/pdf/informe.tex`: tabla y sección P09–P15; se recompila el PDF
  si hay LaTeX instalado.
- `docs/plan/GUION_VIDEO.md`: guion con ambas interfaces, concurrencia y
  escenario de fallo/recuperación. La grabación la hace el equipo.

## Criterios de aceptación (S1..S10)

- **S1** — Cada transición de Saga queda en `order_saga_transitions` con su
  `correlationId`; un test verifica que se escribe en la misma transacción y
  que el agregado por estado coincide con `order_sagas`.
- **S2** — El snapshot devuelve disponibilidad de Java, Python, Go y RabbitMQ,
  procesos por estado y colas pendientes/DLQ desde fuentes reales; con
  payment-service detenido reporta `DOWN` sin afectar al resto del snapshot.
- **S3** — Para una correlación real se devuelven transiciones, eventos
  Outbox/Inbox y reintentos; una correlación desconocida responde 200 con
  `found: false`.
- **S4** — El stream SSE entrega un `snapshot` inicial, eventos con `id`,
  heartbeat, replay por `Last-Event-ID` y `end` en estado terminal; un test de
  integración cubre conexión, replay y cierre.
- **S5** — Una conexión SSE se mantiene > 30 s a través de nginx y del
  gateway; `/api/orders/monitoring/stream` no pasa por el CircuitBreaker ni
  por el TimeLimiter. El navegador no accede a ningún servicio interno.
- **S6** — `/monitoreo` muestra las cuatro familias de disponibilidad,
  procesos, colas, feed en vivo y búsqueda por correlación con datos reales.
- **S7** — El detalle de pedido ya no usa polling: recibe SSE, muestra el
  estado de conexión y al reconectar re-sincroniza con `GET .../saga`.
- **S8** — Con stock 2 y tres pedidos concurrentes de 2 unidades: 1 creado,
  2 rechazados, stock final 0, sin stock negativo ni movimientos duplicados;
  evidencia en log y captura.
- **S9** — P11, P12, P14 y P15 tienen log reproducible y capturas; P15 muestra
  la caída desde el panel y la compensación/recuperación real.
- **S10** — README, diagrama, tabla P01–P15, PDF (si hay toolchain) y guion
  actualizados; `git status` sin artefactos temporales.

## Fases y orden de implementación

1. **Fase 1** (S1): tabla de transiciones y persistencia. Pruebas unitarias.
2. **Fase 2** (S2, S3): snapshot y correlación con clientes de disponibilidad.
3. **Fase 3** (S4, S5): SSE, ruta del gateway y nginx; test de integración.
4. **Fase 4** (S6, S7): hooks, panel y detalle reactivo.
5. **Fase 5** (S8, S9): scripts P11–P15 y evidencias con el stack real.
6. **Fase 6** (S10): documentación, PDF y guion; verificación final.

Cada fase se cierra con `mvn test` (y `spotless:check`/`checkstyle`), `go vet`
+ `go test` para fulfillment, `npm run build`/lint del frontend y evidencia
cuando aplique.

## Riesgos y mitigaciones

- **Puertos ocupados en el host** (otros stacks del usuario): usar un override
  temporal de puertos fuera del repo para las pruebas, como ya se hizo con el
  frontend.
- **SSE cortado por el TimeLimiter del gateway**: ruta dedicada sin filtros de
  resiliencia (S5).
- **nginx acumula la respuesta**: `proxy_buffering off` + `X-Accel-Buffering`.
- **Dos instancias de order-service**: fanout respaldado por la tabla común en
  el primario, no por memoria local.
- **Eureka caído**: se reporta `UNKNOWN`/`DOWN` con motivo, sin inventar estado.
- **Saga síncrona dentro del POST**: el stream global es el canal en vivo para
  el panel; el detalle re-sincroniza por REST al reconectar.
- **EventSource reconecta solo**: el servidor soporta `Last-Event-ID` y el
  cliente cierra el stream al recibir `end`.
- **Credenciales de management**: se derivan de las variables de RabbitMQ ya
  existentes; el vhost se codifica como `%2F`.

## Fuera de alcance

- Autenticación y autorización (el perfil del proyecto no las requiere).
- Re-arquitecturar la Saga a asynchronous messaging: el flujo actual se
  conserva; el SSE observa lo persistido.
- Grabar el video final (lo hace el equipo con el guion actualizado).
- Cambiar la estética del portal de usuario.

## Evidencia de verificación

Verificación local (2026-12-10) con el stack completo de Compose arriba y healthy,
usando los puertos por defecto.

- **S1** — estado: cumplido. `mvn -pl order-service test` en contenedor Maven:
  152 tests, 0 fallos, incluidos `SagaEventStreamServiceTest` (snapshot, replay,
  fanout, filtro por pedido y cierre terminal) y `SagaPersistenceServiceTest`
  (la transición se guarda en la misma transacción). En el stack real,
  `SELECT id, order_number, status FROM order_saga_transitions` devuelve las 6
  transiciones de un pedido (`STARTED`…`COMPLETED`); la tabla se crea por
  Hibernate en volúmenes existentes y por `02-init-schemas.sql` en instalaciones
  nuevas.
- **S2** — estado: cumplido. `curl :8080/api/orders/monitoring/snapshot` → 200
  con `inventory-service`, `order-service` ×2 y `api-gateway` `UP` por Eureka;
  `eureka-server` `UP` (HTTP 200, 59 ms); `payment-service` `UP` (58 ms);
  `fulfillment-service` `UP` (58 ms); `rabbitmq` `UP` (RabbitMQ 3.13.7, 62 ms);
  procesos `CANCELLED`/`CONFIRMED` y Sagas por estado; 8 colas con pendientes y
  DLQ. Durante P15, con payment detenido, solo esa entrada pasó a `DOWN` y el
  resto del snapshot siguió respondiendo.
- **S3** — estado: cumplido. `GET .../correlations/smoke-sse-001` → 200
  `found:true` con 1 Saga, 1 pedido, 6 transiciones y 6 eventos Outbox con sus
  `retryCount`. Correlación inexistente → 200 `found:false` con listas vacías.
  La lectura de DLQ usa `ack_requeue_true` (no consume) y deja un `warning` si
  la API de management no responde.
- **S4** — estado: cumplido. `curl -H 'Last-Event-ID: 3' .../monitoring/stream`
  reprodujo los eventos 4, 5 y 6 (terminal). `.../ORD-.../saga/stream` con
  `Last-Event-ID: 0` reprodujo 1…6 y envió `end`. P12 recibió
  `STARTED → INVENTORY_RESERVED → PAYMENT_PENDING → PAYMENT_AUTHORIZED →
  FULFILLMENT_PENDING → COMPLETED` en vivo y P14 verificó el replay tras
  reconectar.
- **S5** — estado: cumplido. Ruta `order-sse-route` dedicada (sin
  CircuitBreaker ni Retry) declarada antes de `/api/orders/**`; nginx con
  `proxy_buffering off` y timeout de 3600 s. Las conexiones de P12/P14/P15 se
  mantuvieron abiertas a través de nginx y del gateway. El navegador solo llama
  a `/api`; Eureka, payment, fulfillment y RabbitMQ se consultan desde
  `order-service` por la red interna.
- **S6** — estado: cumplido. `/monitoreo` (200 `text/html`, SPA) muestra las
  cuatro familias de disponibilidad, procesos por estado, colas, feed SSE y
  búsqueda por correlación. Usado en P12/P14/P15; capturas en
  `docs/evidencias/screenshots/`.
- **S7** — estado: cumplido. Se eliminó el polling de 3 s de
  `OrderDetailPage`; ahora usa `useEventStream` mientras la Saga no es
  terminal, con badge de conexión, re-sincronización REST al abrir/cerrar y
  botón manual de respaldo. `npm run build` y `npm run lint` en verde; el
  endpoint del stream se verificó por HTTP (S4) y el panel en vivo en
  P12/P14.
- **S8** — estado: cumplido. `node scripts/e2e/p13-concurrent-stock.mjs` →
  `201, 400, 400`; stock 2 (setup) → 0; `reservedStock` 2; movimientos nuevos
  `RESERVATION:1`; sin `RELEASE`; Saga ganadora `COMPLETED`; sin stock
  negativo. El estado de inventario se restauró al final.
- **S9** — estado: cumplido. P11, P12, P14 y P15 con log y capturas.
  P15: `payment-service` `DOWN` visible en el panel, dos `POST` → 422, ambas
  Sagas `COMPENSATED` por SSE, stock 40 → 40, panel `UP` tras reiniciar y
  pedido nuevo `COMPLETED`.
- **S10** — estado: cumplido. README (sección SSE + tabla P01–P15), JSON de
  arquitectura + diagrama Mermaid, `docs/evidencias/README.md`, guion del video
  y PDF recompilado con la sección P09–P15 (11 páginas). El PDF se compiló con
  `local/texlive`; esa imagen no incluye `lmodern`, por lo que el render usa la
  tipografía CM por defecto.

## Notas de implementación

- La Saga es síncrona dentro del `POST /api/orders`: las transiciones se
  persisten mientras la petición está en curso. Por eso el stream **global**
  es el canal en vivo del panel y el stream por pedido re-sincroniza con REST.
- Las lecturas del poller y del monitoreo usan el primario a propósito: una
  réplica con lag perdería transiciones recientes.
- `AvailabilityService` reporta cada dependencia por separado; una caída no
  tumba el snapshot completo.
