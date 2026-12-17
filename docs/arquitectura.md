# Arquitectura de SDCC Móvil

Documento de la app Flutter offline-first del reto **Beyond the Browser**.
Complementa el [README de la app](../src/mobile/README.md), la
[tabla de pruebas](pruebas.md) y el
[guion del video](plan/guion-video-mobile.md).

- **Código:** [`src/mobile/`](../src/mobile/)
- **Backend reutilizado:** `src/api-gateway`, `src/order-service`,
  `src/inventory-service`, `src/payment-service`, `src/fulfillment-service` y
  [`src/auth-service`](../src/auth-service/) (nuevo).
- **Plan de referencia:** [`pdd/plan/beyond-the-browser-flutter.md`](../pdd/plan/beyond-the-browser-flutter.md)

## 1. Vista general

SDCC Móvil es un cliente Android. No reimplementa el dominio de comercio: usa
el API Gateway para pedir catálogo, crear pedidos, consultar el historial y el
estado de la Saga, y para autenticarse. La app mantiene una copia local en
SQLite que es la que alimenta la interfaz, de modo que un arranque en frío sin
red sigue mostrando datos.

```mermaid
flowchart TB
  subgraph DEVICE["Dispositivo Android · SDCC Móvil (Flutter)"]
    direction TB
    UI["Presentación<br/>features/*/presentation<br/>Material 3 · go_router"]
    STATE["Aplicación y estado<br/>Riverpod: AuthController · CartController · CheckoutController<br/>SyncService · ConnectivityService"]
    REPO["Repositorios<br/>ProductRepository · OrderRepository · SagaRepository"]
    LOCAL[("SQLite<br/>sdcc_mobile.db")]
    SECURE[("Almacenamiento seguro<br/>token JWT")]
    PREFS[("shared_preferences<br/>usuario cacheado · carrito")]
    HTTP["Cliente HTTP<br/>dio · token · 401 · log redactado"]
  end

  subgraph BACK["Backend distribuido · Docker Compose"]
    GW["api-gateway :8080"]
    AUTH["auth-service :8085"]
    ORD["order-service"]
    INV["inventory-service"]
    PAY["payment-service"]
    FUL["fulfillment-service"]
    PG[("PostgreSQL<br/>auth_db · orders_db · inventory_db · payments_db · fulfillment_db")]
  end

  UI --> STATE
  STATE --> REPO
  REPO --> LOCAL
  REPO --> HTTP
  STATE --> HTTP
  STATE -. token .-> SECURE
  STATE -. preferencias .-> PREFS
  HTTP --> GW
  GW --> AUTH
  GW --> ORD
  GW --> INV
  ORD --> INV
  ORD --> PAY
  ORD --> FUL
  AUTH --> PG
  ORD --> PG
  INV --> PG
  PAY --> PG
  FUL --> PG
```

## 2. Capas

| Capa | Directorio | Responsabilidad |
|---|---|---|
| **Presentación** | `lib/features/*/presentation`, `lib/app` | Pantallas Material 3, widgets, tema y navegación (`go_router` con shell de tabs y guard de sesión). No habla HTTP ni SQL directamente. |
| **Aplicación / estado** | `lib/features/*/application`, `lib/data/sync` | Controllers y providers de Riverpod: login/logout, carrito, checkout, sincronización y conectividad. Orquesta casos de uso. |
| **Dominio** | `lib/features/*/domain`, `lib/data/models` | Modelos (`Product`, `Order`, `OrderItem`, `Saga`, `PendingOperation`, `AuthUser`) y resultados tipados (`CreateOrderResult`, `CheckoutOutcome`). |
| **Datos** | `lib/data` | Repositorios offline-first, DAOs SQLite, APIs `dio` del Gateway y cola de operaciones pendientes. |
| **Núcleo** | `lib/core` | Configuración, base de datos, cliente HTTP e interceptores, almacenamiento del token, conectividad y jerarquía de errores. |
| **Compartido** | `lib/shared` | Widgets reutilizables entre features. |

La regla de dependencia es hacia dentro: presentación → aplicación → datos →
núcleo. Los tests sustituyen cada frontera con dobles.

## 3. Estructura del repositorio móvil

```text
src/mobile/
├── android/                        # proyecto Android generado + wrapper Gradle versionado
├── lib/
│   ├── main.dart                   # runApp(ProviderScope(child: MobileApp()))
│   ├── app/
│   │   ├── app.dart                # MaterialApp.router
│   │   ├── app_router.dart          # rutas + guard de sesión
│   │   ├── app_shell.dart           # bottom tabs (Catálogo, Carrito, Pedidos, Perfil)
│   │   ├── app_theme.dart
│   │   └── providers.dart           # AppDatabase, TokenStore, dio, evento de sesión expirada
│   ├── core/
│   │   ├── config/app_config.dart   # API_BASE_URL por --dart-define
│   │   ├── connectivity/           # ConnectionStatus, ConnectivityService, probe /actuator/health
│   │   ├── db/app_database.dart     # esquema v2, migraciones, clearAllData()
│   │   ├── error/app_exception.dart # excepciones de dominio y mapeo HTTP
│   │   ├── network/                # api_client, token/401/log, error_mapper
│   │   └── storage/token_store.dart # SecureTokenStore
│   ├── data/
│   │   ├── local/                  # product/order/saga/pending/sync_metadata DAO
│   │   ├── models/                 # modelos y helpers JSON
│   │   ├── remote/                 # product_api, order_api, saga_api
│   │   ├── repositories/           # *_repository_impl, offline_first_watcher, refresh_guard
│   │   └── sync/                   # SyncService, SyncStatus y providers
│   ├── features/
│   │   ├── auth/                   # API, JWT, sesión, limpieza, login
│   │   ├── cart/                   # carrito, persistencia, checkout
│   │   ├── catalog/                # catálogo y detalle de producto
│   │   ├── orders/                 # historial, detalle y Saga
│   │   └── profile/                # usuario, conectividad, sync y logout
│   └── shared/widgets/
├── test/                           # suite automatizada (288 casos)
└── pubspec.yaml
```

## 4. Modelo local (SQLite `sdcc_mobile.db`, esquema v2)

| Tabla | Contenido |
|---|---|
| `products` | Catálogo de `inventory-service` (`product_code` como PK). |
| `orders` | Historial de pedidos (`order_number` único, estado, total, fecha). |
| `order_items` | Líneas de cada pedido. |
| `sagas` | Estado de la Saga por pedido (`status`, `current_step`, `correlation_id`, `failure_reason`, `terminal`). |
| `pending_operations` | Cola de escrituras: `type`, `payload`, `idempotency_key` único, `created_at`, `attempts`, `last_error`, `status` (`pending`/`failed`) y `next_retry_at` (v2). |
| `sync_metadata` | Clave-valor con la última sincronización por recurso (`products`, `orders`, `sagas`). |

Índices por `orders.created_at`, `pending_operations.created_at` y
`sagas.correlation_id`. Las migraciones se registran en `_onUpgrade` subiendo
`schemaVersion`; el esquema v1 nunca se edita en su sitio. La v2 añade
`status` y `next_retry_at` a `pending_operations` (D12); una instalación nueva
crea v1 y recorre las mismas migraciones.

El **token no vive aquí**: va en `flutter_secure_storage`. Al cerrar sesión,
`clearAllData()` vacía todas las tablas de datos en una sola transacción.

## 5. Flujos clave

### 5.1 Lectura offline-first

1. La UI se suscribe a un repositorio.
2. `OfflineFirstWatcher` lee SQLite y emite el estado con `source` y
   `lastUpdatedAt` de `sync_metadata`.
3. En paralelo se lanza el refresco remoto (timeout 5 s), serializado por
   `RefreshGuard` para no duplicar peticiones.
4. Si el Gateway responde: se reemplaza la caché en una transacción y se
   actualiza `sync_metadata`; el estado pasa a `remote`.
5. Si falla: se conserva la caché y el estado queda en `cache`. El error del
   refresco no cierra el stream.

Las lecturas se serializan y se coalescen: varios cambios en las tablas durante
una lectura producen una sola lectura extra.

### 5.2 Escritura con cola idempotente

```mermaid
sequenceDiagram
  actor U as Usuario
  participant C as CheckoutController
  participant R as OrderRepository
  participant Q as pending_operations
  participant S as SyncService
  participant G as API Gateway

  U->>C: Confirmar compra
  C->>R: createOrder(producto, cantidad)
  R->>R: genera Idempotency-Key (UUID v4)

  alt Sin red en el dispositivo
    R->>Q: encola la operación
    R-->>C: OrderPending
  else Con red
    R->>G: POST /api/orders + Idempotency-Key
    alt 201 creado / 200 replay
      G-->>R: pedido confirmado
      R-->>C: OrderConfirmed
    else 4xx definitivo
      G-->>R: rechazo con mensaje
      R-->>C: OrderRejected
    else timeout / error de red / 5xx
      R->>Q: encola con la MISMA clave
      R-->>C: OrderPending
    end
  end

  Note over S: Al reconectar (probe online)
  S->>Q: lee pendientes en FIFO
  S->>G: reenvía con la misma Idempotency-Key
  G-->>S: 201 si es nueva / 200 si ya existía
  S->>Q: elimina la pendiente
```

Detalles de la política:

- Un solo flush a la vez; las llamadas concurrentes comparten el futuro.
- Backoff exponencial 2, 4, 8… hasta 30 s.
- `408`/`429` se consideran reintentables; el resto de `4xx` y el `401` son
  rechazos definitivos.
- Rechazos y esperas se guardan en SQLite (`status`, `next_retry_at`):
  tras reiniciar la app no se reintenta un rechazo y se respeta la espera.
- El envío de cada tipo lo hace su `PendingOperationHandler`
  (`CreateOrderHandler`); el motor no conoce el formato de los pedidos.

### 5.3 Sesión

- `POST /api/auth/login` → JWT + usuario. El token va al almacenamiento seguro
  y el usuario a `shared_preferences`.
- Al arrancar, se restaura la sesión **sin red** si el JWT no está expirado.
- Un `401` en una petición autenticada publica un evento; `AuthController`
  limpia token, preferencias y tablas. El login queda excluido del interceptor
  porque allí un `401` son credenciales incorrectas.
- El logout avisa al backend (best effort) y siempre cierra en local.

### 5.4 Conectividad

`ConnectivityService` combina la red del dispositivo (`connectivity_plus`) con
un probe `GET {API}/actuator/health` (timeout 2 s):

| Estado | Significado | UI |
|---|---|---|
| `online` | Hay red y el backend responde. | «En línea» |
| `offlineDevice` | No hay red (modo avión, sin wifi/datos). | «Sin conexión» |
| `backendUnavailable` | Hay red, pero el backend no contesta. | «Servidor no disponible» |

Las comprobaciones concurrentes se coalescen. El `SyncService` escucha el
stream y dispara el flush al pasar a `online`.

## 6. Decisiones de arquitectura

| # | Decisión | Motivo | Consecuencia |
|---|---|---|---|
| D1 | **SQLite es la fuente local de la UI**; el remoto solo refresca. | Permite arranque en frío sin red y una UI reactiva a cambios de tabla. | Los datos pueden estar desactualizados: se muestra `lastUpdatedAt` y el origen `cache`/`remote`. |
| D2 | **Cola idempotente con la misma clave en los reintentos.** | El backend ya devuelve el pedido creado ante un replay (`200`), así que un reintento no duplica. | La operación solo se borra cuando el backend confirma; un resultado incierto nunca se trata como éxito. |
| D3 | **Conectividad única con señal activa y pasiva.** | «Sin wifi» y «servidor caído» necesitan mensajes distintos, y todas las pantallas deben coincidir. | Un solo `ConnectivityService` global (`appConnectivityProvider`). Probe `/actuator/health` al cambiar la red, al volver a primer plano y en reintentos (2→30 s con azar) mientras el backend no responda; el interceptor `ReachabilityInterceptor` marca `online` ante cualquier respuesta y confirma con un probe ante fallos de red/5xx. |
| D4 | **Sesión segura con borrado total al salir.** | El token es sensible (Keystore, nunca en logs/SQLite) y el móvil puede ser compartido. | Logout y `401` limpian token, preferencias y todas las tablas; otro usuario no ve datos del anterior. |
| D5 | **Repositorios offline-first con watcher único.** | Evita lógica repetida de «caché primero, refresco después» en cada pantalla. | El estado incluye origen y fecha; los errores de refresco no rompen la vista. |
| D6 | **Un cliente `dio` compartido con interceptores.** | Token, `401` y logging se aplican una sola vez y en orden. | El logging nunca imprime cuerpos ni cabeceras sensibles. |
| D7 | **Errores de dominio (`AppException`).** | La UI muestra mensajes accionables y los tests verifican el mapeo sin HTTP. | `mapDioException`/`mapHttpStatus` son el único punto de traducción. |
| D8 | **Carrito en `shared_preferences`.** | Es un dato pequeño, no sensible y sin consultas relacionales. | Se limpia con las preferencias al cerrar sesión. |
| D9 | **Un único flush con backoff.** | Evita carreras y tormentas de reintentos contra un backend caído. | Las operaciones rechazadas quedan visibles con su error y el flush manual puede reintentarlas. |
| D10 | **Pendientes como modelo de lectura de la cola.** | `orders` es caché del servidor y el refresco la reemplaza entera (D1). | Los pedidos sin confirmar se muestran en Pedidos desde `pending_operations` y desaparecen al sincronizarse; al vaciarse la cola se refresca el historial. Nunca se escriben en `orders`. |
| D11 | **El checkout pendiente vacía el carrito, con diario de recuperación.** | Conservar el carrito tras encolar permitía duplicar el pedido con otra `Idempotency-Key`. | Cada operación lleva un `checkoutId` local (no viaja al backend). Se anota el checkout en curso antes de encolar; si la app se cierra antes de vaciar el carrito, al arrancar se reconcilia con la cola. |
| D12 | **Estado de la cola en SQLite y motor con manejadores por tipo.** | Los rechazos vivían en memoria y se reintentaban tras cada reinicio; el motor conocía el formato de los pedidos. | Migración v2: `pending_operations.status` (`pending`/`failed`) y `next_retry_at`. El backoff usa los intentos acumulados y sobrevive al reinicio. `SyncService` delega el envío en un `PendingOperationHandler` registrado por `type` (`CreateOrderHandler`). Un rechazo definitivo queda en Pedidos con «Restaurar al carrito» o «Descartar»; la cola nunca lo borra sola. |
| D13 | **Sincronización en segundo plano y logs estructurados.** | Con la app cerrada la cola no se enviaba hasta volver a abrirla; no había trazas para diagnosticar la conectividad en el dispositivo. | WorkManager (`NetworkType.connected`): tarea periódica de ~15 min y otra única al pasar a segundo plano con pedidos en cola. Corre en su propio aislado con base, cliente HTTP y token propios, reutiliza `SyncService` y no espera dentro de la tarea: ante un fallo deja `next_retry_at` y termina. `JsonLineLogger` escribe una línea JSON por evento (`connectivity.changed`, `sync.sent`, `sync.retry`, `sync.rejected`, `sync.flush`, `sync.background.*`) sin tokens, correos ni payloads. |

## 7. Integración con el backend

- **Gateway (`:8080`):** expone `/api/auth/**` → `lb://auth-service`,
  `/api/orders/**`, `/api/inventory/**` y las rutas de documentación OpenAPI por
  servicio, con Circuit Breaker y reintentos solo en `GET`.
- **`auth-service` (`:8085`):** Spring Boot + JWT HS256 + BCrypt, base propia
  `auth_db` en el PostgreSQL primario, registrado en Eureka. Endpoints
  `POST /api/auth/login`, `GET /api/auth/me` y `POST /api/auth/logout` (`204`;
  el JWT es sin estado y el cierre real es local).
- **Pedidos:** el `POST /api/orders` recorre la Saga orquestada por
  `order-service`; por eso el timeout de recepción de la app es de 30 s y el de
  lectura de 5 s.

## 8. Verificación

- `flutter analyze` y `flutter test` en CI
  ([workflow](../.github/workflows/flutter-mobile.yml)).
- 288 pruebas automatizadas sin red real, 92.3% de cobertura de líneas (ver [`pruebas.md`](pruebas.md)).
- P01–P10 en dispositivo: **realizadas** el 2026-12-16 en Infinix X6515,
  10/10 PASS ([evidencias](evidencias/mobile/README.md)).

## 9. Límites conocidos

- Solo Android; la APK entregada es debug.
- El tráfico de demo es HTTP en claro: la APK debug ya declara
  `network_security_config` que lo permite (en todos los hosts, no solo el
  de demo); un build de release exigiría HTTPS.
- La cola cubre la creación de pedidos; no hay reconciliación de conflictos
  más allá de la idempotencia.
- Sin push ni SSE en la app.
