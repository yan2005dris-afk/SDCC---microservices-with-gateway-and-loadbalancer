# Plan PDD: App móvil Flutter offline-first (reto Beyond the Browser)

Status: plan

## Objetivo

Construir **SDCC Móvil**, una aplicación Flutter para Android que reutilice el
sistema distribuido existente (Gateway, pedidos, inventario, pagos,
fulfillment, RabbitMQ, PostgreSQL) y cumpla el reto *Beyond the Browser*:
APK instalable, cinco o más pantallas, autenticación, integración remota real,
persistencia local y funcionamiento offline-first con degradación controlada.
Entrega: 17 de diciembre de 2026.

## Contexto de partida

- Backend distribuido ya operativo: `order-service` (Saga), `inventory-service`,
  `payment-service`, `fulfillment-service`, `api-gateway`, Eureka, RabbitMQ y
  PostgreSQL con réplicas.
- Frontend web React existente (tienda + panel de monitoreo) que se mantiene
  como versión web/PWA; la app móvil es un cliente Flutter aparte.
- El sistema **no tiene autenticación**: hay que añadirla.
- No hay Flutter ni Android SDK instalados en esta máquina; la APK se compila
  en CI (GitHub Actions) y el SDK local se instala solo para `analyze`/`test`.

## Decisiones de diseño

D1. **Flutter (Ruta A)** por decisión del equipo: ya conocen PWA y quieren
aprender una tecnología móvil nueva. Consecuencia asumida: la UI móvil se
reescribe en Dart y no se reutilizan los componentes React.

D2. **Reutilizar el backend** en lugar de crear uno nuevo: la app consume el
Gateway (`/api/orders`, `/api/inventory`, `/api/orders/{n}/saga` y el stream
SSE).

D3. **`auth-service` nuevo** (Java/Spring Boot + JWT) con su propia base
`auth_db`, registrado en Eureka y enrutado por el Gateway. La app guarda el
token en `flutter_secure_storage`.

D2/D3 mantienen la separación de responsabilidades del sistema existente.

D4. **Offline-first real**: SQLite es la fuente para la UI; el repositorio
devuelve lo local al instante y refresca desde el Gateway en segundo plano
(stale-while-revalidate). Sin conexión se navega y consulta igual.

D5. **Escritura offline con idempotencia**: la cola de operaciones pendientes
guarda el `Idempotency-Key`; el backend ya devuelve el mismo pedido en un
reintento (`200`), así que sincronizar dos veces nunca duplica.

D6. **Nunca éxito sin confirmación**: si el `POST` no trae respuesta, la
operación queda «pendiente de sincronizar», no «pedido creado».

D7. **APK desde CI**: `subosito/flutter-action` + el Android SDK del runner;
artefacto descargable y Release con la APK. Local queda para análisis y tests.

D8. **Sin secretos en el repositorio**: secreto JWT y credenciales demo por
variables de entorno; `.env.example` con valores ficticios.

## Stack

| Necesidad | Elección |
|---|---|
| SDK | Flutter estable (Dart 3), Material 3 |
| Navegación | `go_router` (shell de tabs + stacks) |
| Estado | `riverpod` (alternativa simple: `provider`) |
| HTTP | `dio` (interceptores de token, timeouts, logging) |
| Persistencia local | `sqflite` + `path_provider` |
| Token | `flutter_secure_storage` |
| Conectividad | `connectivity_plus` + probe HTTP al Gateway |
| Metadatos | `shared_preferences` (última sincronización, usuario) |
| Fechas | `intl` |
| Pruebas | `flutter_test`, `sqflite_common_ffi`, `mocktail` |

## Estructura del repositorio

```text
src/
├── mobile/                    # app Flutter (equivale a "mobile/" del reto)
│   ├── lib/
│   │   ├── main.dart
│   │   ├── app/               # router, tema, shell de navegación
│   │   ├── core/              # config, red, almacenamiento, conectividad, errores
│   │   ├── data/              # modelos, daos SQLite, api remota, repositorios, sync
│   │   ├── features/          # auth, catálogo, carrito, pedidos, perfil
│   │   └── shared/            # widgets y utilidades
│   ├── test/
│   ├── android/
│   └── pubspec.yaml
├── auth-service/              # servicio Java de autenticación (nuevo)
├── api-gateway/ ...           # backend existente
.github/workflows/flutter-mobile.yml
docs/
├── arquitectura.md            # entregable del reto (diagrama y decisiones)
├── pruebas.md                 # P01–P10 con resultados
└── evidencias/mobile/         # capturas y logs de las pruebas
```

La estructura referencial del reto (`mobile/`, `backend/`, `docs/`) se mapea
así: `mobile/` → `src/mobile/`, backend → `src/` (servicios existentes +
`auth-service`), documentación → `docs/`.

## Arquitectura de la app

```text
┌────────────────────────────── Presentación ──────────────────────────────┐
│  Login · Catálogo · Producto · Carrito · Checkout · Pedidos · Saga · Perfil│
│  go_router (shell con bottom tabs) · Riverpod (estado) · Material 3        │
└──────────────────────────────────┬────────────────────────────────────────┘
                                   │
┌───────────────────────── Lógica de aplicación ───────────────────────────┐
│  AuthController · CatalogController · CartController · OrdersController   │
│  SyncService · ConnectivityService (red del dispositivo + probe backend)  │
└──────────────────────────────────┬────────────────────────────────────────┘
                                   │
┌────────────────────────-- Repositorios ──────────────────────────────────┐
│  ProductRepository · OrderRepository · AuthRepository · PendingRepository│
│  Estrategia: local primero, remoto en segundo plano, cola si no hay red   │
└─────────────┬───────────────────────────────────────────┬────────────────┘
              │                                           │
┌─────────────▼─────────────┐               ┌─────────────▼────────────────┐
│  Fuente local (SQLite)     │               │  Fuente remota (dio)          │
│  sqflite · secure storage │               │  api-gateway :8080            │
└───────────────────────────┘               └───────────────────────────────┘
```

## Modelo local (SQLite `sdcc_mobile.db`)

```sql
products(product_code TEXT PRIMARY KEY, name TEXT, description TEXT,
         stock INTEGER, unit_price REAL, updated_at TEXT)
orders(id INTEGER PRIMARY KEY, order_number TEXT UNIQUE, customer_name TEXT,
       status TEXT, total_amount REAL, created_at TEXT)
order_items(id INTEGER, order_id INTEGER, product_code TEXT, product_name TEXT,
            quantity INTEGER, unit_price REAL, subtotal REAL)
sagas(order_number TEXT PRIMARY KEY, status TEXT, current_step TEXT,
      correlation_id TEXT, failure_reason TEXT, terminal INTEGER, updated_at TEXT)
pending_operations(id INTEGER PRIMARY KEY AUTOINCREMENT, type TEXT,
      payload TEXT, idempotency_key TEXT UNIQUE, created_at TEXT,
      attempts INTEGER NOT NULL DEFAULT 0, last_error TEXT)
sync_metadata(key TEXT PRIMARY KEY, value TEXT)   -- última sync por recurso
```

Índices por `orders.created_at`, `pending_operations.created_at` y
`sagas.correlation_id`. El token **no** va en SQLite: va en almacenamiento
seguro del sistema.

## Flujos clave

**Lectura (catálogo, pedidos, Saga).** El repositorio emite primero lo de
SQLite (marcado con su `updated_at`), luego intenta el Gateway con timeout de
5 s; si responde, reemplaza la caché en una transacción y actualiza
`sync_metadata`; si falla, conserva la caché y marca el estado como
«desactualizado» o «sin conexión».

**Escritura (crear pedido).**
1. Se genera un `Idempotency-Key` (UUID) al iniciar el checkout.
2. Si hay conexión: `POST /api/orders`. `201` → éxito confirmado; `4xx` →
   rechazo definitivo; timeout/error de red → cola pendiente (nunca éxito).
3. Si no hay conexión: se guarda en `pending_operations` y se muestra
   «pendiente de sincronizar».
4. Al reconectar, `SyncService` reenvía con la misma clave: el backend
   responde `200` con el pedido ya creado si el primer intento sí llegó.

**Conectividad.** `connectivity_plus` informa de la red del dispositivo; un
probe `GET {API}/actuator/health` con timeout de 2 s distingue:
`online`, `offlineDevice` (sin red) y `backendUnavailable` (hay internet pero
el sistema no responde). Se reintenta con backoff (2, 4, 8… hasta 30 s) y al
volver se dispara la sincronización.

**Sesión.** Token en `flutter_secure_storage`; al iniciar, si existe y no está
expirado se entra directo (modo offline permitido). Un `401` del backend fuerza
logout. El logout borra token, preferencias y **todas** las tablas locales
(evita que otro usuario del dispositivo vea datos ajenos, RF12).

## Backend: `auth-service`

- Spring Boot 3.4 + `spring-boot-starter-web`, `data-jpa`, Eureka, validación,
  `spring-security-crypto` (BCrypt) y JJWT (HS256).
- Base propia `auth_db` en el mismo PostgreSQL primario (se crea en
  `02-init-schemas.sql`; en volúmenes existentes, un `CREATE DATABASE auth_db`
  documentado). Tabla `users(id, email UNIQUE, password_hash, display_name,
  created_at)`.
- Endpoints:
  - `POST /api/auth/login` `{email, password}` → `200 {token, expiresAt, user}`
    o `401`.
  - `GET /api/auth/me` (Bearer) → usuario.
  - `POST /api/auth/logout` → `204` (opcional; el logout local es suficiente).
- Secreto `AUTH_JWT_SECRET`, expiración `AUTH_TOKEN_TTL` y usuario demo
  `AUTH_DEMO_EMAIL`/`AUTH_DEMO_PASSWORD` por entorno; el usuario se crea al
  arrancar hasheando la contraseña en runtime (nada de secretos en el repo).
- Gateway: ruta `/api/auth/**` → `lb://auth-service`; `auth-service` en
  `compose.yaml` (puerto interno 8085) con healthcheck.

## Pantallas (mínimo 5; propuestas 8)

1. **Login** (credenciales, error, carga).
2. **Catálogo** (búsqueda, refresco, banner offline, última actualización).
3. **Detalle de producto** (stock, precio, agregar al carrito).
4. **Carrito** (cantidades, total).
5. **Checkout** (resultado confirmado / pendiente / rechazado).
6. **Pedidos** (historial local + remoto).
7. **Detalle del pedido y Saga** (línea de tiempo; SSE opcional).
8. **Perfil** (usuario, conectividad, última sync, pendientes, logout).

Navegación: shell con bottom tabs (Catálogo, Pedidos, Perfil) + botón central
de carrito, con stacks para producto, carrito, checkout y detalle.

## Offline first: niveles y pruebas del reto

| Nivel | Implementación |
|---|---|
| 1 — Interfaz offline | Assets compilados en la APK; arranque en frío sin red leyendo SQLite. |
| 2 — Lectura offline | Catálogo, pedidos y Saga persistidos; listado y detalle desde caché con fecha de actualización. |
| 3 — Escritura offline (opcional) | `pending_operations` + sincronización idempotente al reconectar. |

Mapeo de las pruebas de supervivencia:

| Prueba | Cómo se demuestra |
|---|---|
| P01 APK | `app-debug.apk` de CI instalada en Android; captura de la app abierta. |
| P02 Login + datos remotos | Login real y catálogo/pedidos traídos del Gateway; log de peticiones. |
| P03 Modo avión | Banner «sin conexión»; la UI sigue navegable. |
| P04 Cierre y apertura offline | Force stop, modo avión, reapertura: arranca y entra directo. |
| P05 Navegación de datos guardados | Catálogo, producto y pedidos desde SQLite. |
| P06 Operación con confirmación remota | Checkout offline → «pendiente», nunca «creado». |
| P07 Reconexión y actualización | Al quitar modo avión, sync automática y datos frescos. |
| P08 Cambio en el servidor | Modificar stock/pedido por API, refrescar en la app y verlo. |
| P09 Backend detenido (con internet) | Probe falla → «servidor no disponible»; la parte local sigue. |
| P10 Backend restablecido | La app se recupera sin reinstalar. |

## Seguridad y observabilidad

- Token solo en almacenamiento seguro; nunca en logs ni en SQLite.
- HTTPS recomendado en despliegue público; para la demo con el backend en la
  laptop, permitir cleartext solo en el APK de pruebas mediante
  `network_security_config` acotado al host de demo.
- Logs de la app con niveles y sin credenciales; los errores de red se muestran
  con mensajes accionables y se guardan en un buffer consultable en Perfil.
- Timeouts finitos: conexión 5 s, recepción 30 s (el `POST` de pedido recorre
  toda la Saga); reintentos solo con idempotencia.

## APK y CI

`.github/workflows/flutter-mobile.yml`:

```yaml
on:
  push: { paths: ["src/mobile/**", ".github/workflows/flutter-mobile.yml"] }
  workflow_dispatch:
  tags: ["mobile-v*"]
jobs:
  build:
    runs-on: ubuntu-latest
    defaults: { run: { working-directory: src/mobile } }
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with: { channel: stable, cache: true }
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test
      - run: flutter build apk --debug
      - uses: actions/upload-artifact@v4
        with: { name: sdcc-mobile-apk, path: src/mobile/build/app/outputs/flutter-apk/app-debug.apk }
      # En un tag mobile-v*: publicar el APK en GitHub Releases.
```

La APK release firmada es opcional; la debug es instalable y suficiente para la
entrega, documentando la diferencia.

## Pruebas

- **Unitarias:** repositorios (remoto falso + SQLite en memoria con
  `sqflite_common_ffi`), cola idempotente (doble envío = un pedido), máquina de
  estados de conectividad, mapeo de errores HTTP.
- **De widgets:** login con error, banner offline, lista de catálogo y estado
  vacío.
- **Manuales (reto):** P01–P10 con capturas y log en `docs/evidencias/mobile/`.

## Fases y orden

1. **Fase 0** (T1, T2): scaffold + CI que produce la primera APK instalable.
2. **Fase 1** (T3, T4, T7): `auth-service`, login y sesión persistida.
3. **Fase 2** (T5, T6, T8): SQLite, repositorios offline-first y catálogo.
4. **Fase 3** (T9, T10): checkout online, pedidos y Saga.
5. **Fase 4** (T11, T12): conectividad, actualización, sincronización de pendientes.
6. **Fase 5** (T13, T14): pruebas automatizadas y P01–P10.
7. **Fase 6** (T15, T16): documentación, PDF, Release y guion del video.

## Criterios de aceptación (S1..S12)

- **S1** — `flutter analyze` y `flutter test` en verde; el workflow produce
  `app-debug.apk` instalable en Android sin servidor de desarrollo.
- **S2** — Al menos cinco pantallas conectadas por `go_router`, con tabs y
  stacks funcionales.
- **S3** — Login real contra `auth-service`; el token persiste entre reinicios
  en almacenamiento seguro; logout limpia token y datos locales.
- **S4** — Consultas y creación de pedido reales por el Gateway (demostrado en
  P02 y P08).
- **S5** — Catálogo, pedidos y Saga sobreviven al cierre de la app (SQLite) y
  cada recurso muestra su fecha de última actualización.
- **S6** — Tras una primera inicialización, la app arranca, navega y consulta
  datos en modo avión (P03–P05).
- **S7** — La UI distingue sin red de backend caído (P03 y P09) y actualiza al
  reconectar (P07).
- **S8** — Checkout sin red queda pendiente; al reconectar se sincroniza una sola vez y el servidor confirma (idempotencia).
- **S9** — Ante error, timeout o respuesta inválida no hay cierre inesperado ni
  spinner infinito; siempre hay estado de error o reintento.
- **S10** — Sin secretos en el repo; logs sin token ni contraseña.
- **S11** — P01–P10 documentadas con evidencia.
- **S12** — APK en GitHub Releases, README completo, PDF con enlaces y video
  de 5–8 min con todo el equipo.

## División del trabajo (4 personas)

### Contratos compartidos (día 1, antes de paralelizar)

Se congelan al inicio para que los cuatro trabajen en paralelo sin pisarse:

- Modelos y esquema SQLite (`Product`, `Order`, `OrderItem`, `Saga`, `PendingOperation`).
- Interfaces de repositorio y estados (`ConnectionStatus`, `SyncState`, `DataSource`).
- Rutas de `go_router` y nombres de providers de Riverpod.
- Contrato de `auth-service` (endpoints, payloads, códigos HTTP).
- Estilo de errores (`AppException` y su mapeo a mensajes de UI).

Cualquier cambio a un contrato se avisa en el chat del equipo antes de tocarlo.

### Paquetes funcionales

| Plan | Responsable propuesto | Alcance | Entregable | Depende de |
|---|---|---|---|---|
| **W1 · Núcleo, infraestructura y CI** | Yandris | Scaffold Flutter, tema, shell de navegación, Riverpod, `dio`, almacenamiento seguro, conectividad, `AppDatabase`, workflow de la APK | App base con tabs que compila APK en CI y expone los servicios del núcleo | — |
| **W2 · Autenticación y sesión** | Gino | `auth-service` (JWT, BCrypt, Dockerfile, Compose, ruta del Gateway), pantalla de login, token seguro, logout con limpieza | Login real, sesión persistida y cierre seguro | W1 (app); backend es independiente |
| **W3 · Catálogo, pedidos y lectura offline** | Allison | DAOs de productos/pedidos/ítems/Sagas, repositorios local-first, pantallas de catálogo, producto, pedidos y Saga, última actualización y refresco | Lectura remota y offline de punta a punta | W1 |
| **W4 · Carrito, checkout, escritura offline y sync** | Andy | Carrito, checkout, cola `pending_operations`, `SyncService`, reconciliación idempotente, degradación controlada | Compra online y diferida sin falsos éxitos | W1, W2, W3 |
| **W5 · Documentación y evidencias** | Todos | README, `docs/arquitectura.md`, `docs/pruebas.md`, PDF de enlaces y video | Entrega completa | W1–W4 |

La carga está balanceada: W1 es la ruta crítica del día 1–2, W2 mezcla backend y app, W3 concentra pantallas y W4 la lógica más delicada (offline/sync). Los nombres son una propuesta intercambiable según la experiencia de cada quien.

Los briefs completos por paquete están en [`docs/plan/mobile/`](../../docs/plan/mobile/README.md) (índice con contratos compartidos, rutas, hitos y reglas); cada archivo `W1…W5` es autónomo para entregárselo a una persona.

### Pruebas P01–P10 asignadas

| Prueba | Dueño |
|---|---|
| P01 (APK) y P04 (arranque offline) | W1 |
| P02 (login + datos reales) y P03 (modo avión) | W2 |
| P05 (navegar datos guardados) y P08 (cambio en servidor) | W3 |
| P06 (operación pendiente), P07 (reconexión), P09/P10 (backend caído/restablecido) | W4 |

Cada dueño deja su captura y log en `docs/evidencias/mobile/`.

### Reglas de colaboración

- Cada persona trabaja en `features/<suya>` y en sus archivos; `core/` y el esquema SQLite solo los tocan W1/W3 de mutuo acuerdo.
- Ramas cortas por persona → PR a `feat/beyond-the-browser-flutter`; W1 integra y resuelve conflictos.
- Cada feature entra con sus pruebas (`flutter test`) y `flutter analyze` en verde.
- Sincronización diaria de 15 minutos: contratos, bloqueos y estado de la APK.
- Hitos: día 2 APK en CI; día 4 login + catálogo offline; día 5 checkout + sync; día 6 P01–P10; día 7 entrega.

## Riesgos y mitigaciones

- **Curva de Flutter en una semana** → Material 3 estándar, pocos widgets
  propios, Fase 0 con APK funcionando desde el día 1.
- **Android SDK local ausente** → compilación en CI; local solo
  `analyze`/`test` con el SDK de Flutter.
- **Autenticación añade alcance** → `auth-service` mínimo (login, me, JWT);
  el logout local es suficiente.
- **Backend en laptop y teléfono en otra red** → `API_BASE_URL` por
  `--dart-define` con la IP de la LAN y cleartext acotado para la demo.
- **Escritura offline fuera de tiempo** → es Nivel 3 y se recorta primero;
  lo obligatorio (Niveles 1 y 2) no depende de ella.
- **Video con todo el equipo** → guion corto por bloques y ensayo previo.

## Fuera de alcance

- Publicar en Play Store (no se requiere).
- Versiones iOS/escritorio (opcionales; se documenta que Flutter las permitiría).
- Migrar la web React a Flutter: se mantiene como versión web/PWA.
- SSE en la app móvil (opcional; el backend ya lo expone).

## Evidencia de verificación

*(Se completa durante la implementación: una entrada por spec con comando,
exit code, salida observada y enlace al archivo.)*

- **S1** — estado: pendiente.
- **S2** — estado: pendiente.
- **S3** — estado: pendiente.
- **S4** — estado: pendiente.
- **S5** — estado: pendiente.
- **S6** — estado: pendiente.
- **S7** — estado: pendiente.
- **S8** — estado: pendiente.
- **S9** — estado: pendiente.
- **S10** — estado: pendiente.
- **S11** — estado: pendiente.
- **S12** — estado: pendiente.
