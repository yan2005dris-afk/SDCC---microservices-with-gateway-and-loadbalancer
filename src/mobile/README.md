# SDCC Móvil · app Android Flutter offline-first

Aplicación Android del reto **Beyond the Browser** para el sistema distribuido de
comercio de SDCC. Reutiliza el backend existente (API Gateway, pedidos,
inventario, pagos, fulfillment y el nuevo `auth-service`) y añade un cliente
móvil Flutter que funciona sin conexión: la interfaz lee siempre de SQLite y se
refresca desde el Gateway cuando hay red.

> **Estado de la entrega:** la suite automatizada está en verde y la APK está
> publicada en GitHub Releases; las pruebas P01–P10 en dispositivo y el video
> **siguen pendientes**.
> Todo lo que depende de ellos se marca `PENDIENTE` en este documento; no hay
> capturas ni resultados inventados.

## Integrantes

- Yandris Rivera Torres
- Gino Bermúdez
- Allison Reyes
- Andy Alejandro

El plan reparte el trabajo en paquetes funcionales intercambiables: **W1**
(núcleo, infraestructura y CI), **W2** (autenticación y sesión), **W3**
(catálogo y lectura offline) y **W4** (carrito, checkout y sincronización). La
propuesta de reparto vive en [`docs/plan/mobile/README.md`](../../docs/plan/mobile/README.md).

## Tecnologías y justificación

| Tecnología | Uso en la app | Por qué |
|---|---|---|
| **Flutter / Dart** (Material 3) | UI Android | Una sola base de código, APK nativa y widgets Material. El equipo ya conocía web/PWA y quiso aprender una tecnología móvil nueva (decisión D1 del plan). |
| **go_router** | Navegación | Rutas declarativas, shell con tabs persistentes y un `redirect` central para el guard de sesión. |
| **Riverpod** | Estado | Providers testeables, sustituibles con `overrideWithValue` en pruebas y sin depender del `BuildContext`. |
| **dio** | HTTP contra el Gateway | Interceptores encadenados (token, 401, logging), timeouts finitos y mapeo único de errores. |
| **sqflite (SQLite)** | Persistencia local | Fuente de verdad para la UI: datos relacionales, transacciones, índices y consultas observables por tabla. |
| **flutter_secure_storage** | Token de sesión | En Android usa Keystore/EncryptedSharedPreferences. El token nunca se escribe en SQLite ni en los logs. |
| **shared_preferences** | Preferencias no sensibles | Usuario cacheado para arrancar sin red y carrito (dato pequeño de tipo clave-valor). |
| **connectivity_plus + probe HTTP** | Conectividad | Distingue «sin red en el dispositivo» de «hay red pero el backend no responde». |
| **uuid** | Idempotencia | Genera la `Idempotency-Key` de cada intento de compra, que se conserva en los reintentos. |
| **Cola idempotente** (`pending_operations` + `Idempotency-Key`) | Escrituras offline | Cada reintento reenvía la misma clave: si el primer envío llegó, el backend responde `200` con el pedido ya creado y nunca se duplica. |
| **path** | Rutas de archivos | Construye la ruta de `sdcc_mobile.db` de forma portable. |

Versiones exactas: [`pubspec.yaml`](pubspec.yaml) y [`pubspec.lock`](pubspec.lock).

## Requisitos

- **Flutter estable** con **Dart 3.12 o superior** (`environment.sdk` del
  `pubspec.yaml`). El workflow de CI usa el canal `stable`.
- **JDK 17 + Android SDK** para compilar la APK; en CI los pone el runner de
  GitHub Actions. Sin ellos se puede hacer `analyze` y `test`, pero no el build.
- Un **dispositivo Android o emulador** para instalar la APK. El almacenamiento
  seguro asume API 23+; el `minSdk` efectivo lo fija Flutter.
- El **backend en ejecución** (Docker + Docker Compose) para probar login,
  catálogo y pedidos reales.

## Instalación y ejecución

### 1. Dependencias de la app

```bash
cd src/mobile
flutter pub get
```

### 2. Backend

Desde la raíz del repositorio:

```bash
test -e .env || cp .env.example .env
docker compose up -d --build --wait --wait-timeout 300
docker compose ps
```

El Gateway queda en `http://localhost:8080`, `auth-service` en el puerto
`8085` y Eureka en `8761`. Si el volumen de PostgreSQL ya existía,
`02-init-schemas.sql` no se vuelve a ejecutar y hay que crear la base de
autenticación a mano:

```bash
docker compose exec -T postgres-primary sh -lc \
  'psql -U "$POSTGRES_USER" -d postgres -c "CREATE DATABASE auth_db;"'
```

El procedimiento completo del backend está en el
[README raíz](../../README.md).

### 3. Ejecutar la app

Con el emulador Android (el host se ve como `10.0.2.2`):

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8080
```

Con un dispositivo físico, en la misma red que la laptop, usando su IP de LAN:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.10:8080
```

`API_BASE_URL` es una constante de compilación (`String.fromEnvironment`):
cambiarla exige volver a compilar o reiniciar la app con otro `--dart-define`.

### 4. Usuario de demostración

Con los valores ficticios de `.env.example`:

| Campo | Valor por defecto |
|---|---|
| Correo | `demo@sdcc.local` |
| Contraseña | `demo_password_change_me` |

Se cambian con `AUTH_DEMO_EMAIL` y `AUTH_DEMO_PASSWORD` en el entorno del
`auth-service`; no son secretos reales y no deben usarse fuera de la demo.

## Generar e instalar la APK

Compilación local (requiere Android SDK y JDK):

```bash
cd src/mobile
flutter build apk --debug
# Salida: build/app/outputs/flutter-apk/app-debug.apk
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

También se puede copiar el APK al teléfono e instalarlo manualmente habilitando
la instalación de orígenes desconocidos.

En CI, [`.github/workflows/flutter-mobile.yml`](../../.github/workflows/flutter-mobile.yml)
ejecuta `flutter pub get`, `analyze`, `test` y `build apk --debug` en cada cambio
de `src/mobile/**` (o PR), sube el artefacto `sdcc-mobile-apk` y publica un
Release cuando se crea un tag `mobile-v*`.

- **APK publicada (GitHub Releases):** [descarga directa](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/releases/latest/download/sdcc-ecommerce.apk)
  · [página del release `mobile-v1.0.0`](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/releases/tag/mobile-v1.0.0).
  Apunta al backend público `https://ecommerce-api.alissonreyes.me`; se compiló con
  `flutter build apk --debug --dart-define=API_BASE_URL=https://ecommerce-api.alissonreyes.me`.
- La APK de entrega es **debug**, firmada con la clave de debug. Una release
  firmada es opcional y no forma parte de lo entregado.

> **Nota de red:** la app de demo habla HTTP en claro contra el Gateway
> (`http://…:8080`). El APK de pruebas (debug) declara un
> `networkSecurityConfig` que permite tráfico en claro solo en debug; un build
> de release queda cerrado y exigiría HTTPS. El permiso `INTERNET` está en el
> manifiesto de debug, que es el que usa la APK entregada.

## Configuración

| Nombre | Ámbito | Valor por defecto | Para qué |
|---|---|---|---|
| `API_BASE_URL` | App (`--dart-define`) | `http://10.0.2.2:8080` | URL base del API Gateway. Emulador: `10.0.2.2`; dispositivo físico: IP de la LAN. |
| `AUTH_JWT_SECRET` | Backend (`auth-service`) | Valor ficticio de `.env.example` | Firma HS256 del JWT (mínimo 32 caracteres). En un entorno real se define en `.env`. |
| `AUTH_TOKEN_TTL` | Backend | `PT8H` | Vigencia del token. La app restaura la sesión sin red mientras no expire. |
| `AUTH_DEMO_EMAIL` / `AUTH_DEMO_PASSWORD` | Backend | `demo@sdcc.local` / `demo_password_change_me` | Usuario demo creado al arrancar con la contraseña hasheada en runtime. |

**Sesión:** el login llama a `POST /api/auth/login` a través del Gateway. El JWT
se guarda en almacenamiento seguro y el usuario (nombre y correo) en
`shared_preferences` para mostrarlo sin red. Un `401` autenticado fuerza el
cierre de sesión; el logout borra token, preferencias y **todas** las tablas
locales.

## Arquitectura

La app separa presentación, estado, repositorios, fuentes de datos y núcleo
transversal. El detalle y el diagrama están en
[`docs/arquitectura.md`](../../docs/arquitectura.md).

```text
src/mobile/
├── android/                     # proyecto Android y wrapper de Gradle versionado
├── lib/
│   ├── main.dart                # runApp + ProviderScope
│   ├── app/                     # MobileApp, router con guard, shell de tabs, tema, providers
│   ├── core/
│   │   ├── config/              # AppConfig (API_BASE_URL)
│   │   ├── connectivity/        # ConnectionStatus + probe red/backend
│   │   ├── db/                  # AppDatabase (SQLite v1 y migraciones)
│   │   ├── error/               # AppException y mapeo HTTP
│   │   ├── network/             # dio, interceptores token/401/log, error_mapper
│   │   └── storage/             # TokenStore sobre flutter_secure_storage
│   ├── data/
│   │   ├── local/               # DAOs SQLite
│   │   ├── models/              # Product, Order, OrderItem, Saga, PendingOperation
│   │   ├── remote/              # APIs dio del Gateway
│   │   ├── repositories/        # repositorios offline-first, watcher, guard de refresco
│   │   └── sync/                # SyncService, estado y providers
│   ├── features/                # auth, cart, catalog, orders, profile
│   └── shared/widgets/
├── test/                        # suite automatizada (245 casos al redactar)
├── pubspec.yaml
└── README.md
```

### Pantallas

| Pantalla | Ruta | Función |
|---|---|---|
| Login | `/login` | Credenciales contra `auth-service`, carga y error. |
| Catálogo | `/catalog` | Búsqueda local, refresco, banner de conexión y última actualización. |
| Producto | `/catalog/:productCode` | Detalle, stock, precio y «Agregar al carrito». |
| Carrito | `/cart` | Líneas, cantidades y total; badge en la barra. |
| Checkout | `/checkout` | Resultado explícito: confirmado, pendiente o rechazado. |
| Pedidos | `/orders` | Historial local/remoto y fecha de la última sincronización. |
| Pedido y Saga | `/orders/:orderNumber` | Detalle y línea de tiempo de la Saga. |
| Perfil | `/profile` | Usuario, conectividad, última sync, pendientes, «Sincronizar ahora» y logout. |

Son ocho pantallas conectadas por `go_router`, por encima del mínimo de cinco
del reto.

## Estrategia offline

**Lecturas (catálogo, pedidos y Saga).** SQLite es la fuente de la UI. El
repositorio emite primero la caché con su fecha de `sync_metadata` y lanza el
refresco al Gateway en segundo plano (timeout de 5 s). Si el Gateway responde,
reemplaza la caché en una transacción; si falla, conserva la caché. El estado
expone `source` (`remote`/`cache`) y `lastUpdatedAt`, y nunca propaga el error
del refresco como cierre del stream.

**Escrituras (crear pedido).**

1. Se genera una `Idempotency-Key` (UUID v4) al iniciar el intento y se
   conserva durante todo el checkout.
2. Sin red: la operación se guarda en `pending_operations` y el resultado es
   **pendiente**, nunca «creado».
3. Con red: `POST /api/orders`.
   - `201`/`200` → pedido confirmado.
   - `4xx` definitivo → rechazo con el mensaje del servidor.
   - timeout, error de red o `5xx` → se encola con la **misma** clave (el
     resultado remoto es desconocido; jamás se asume éxito).
4. Al reconectar, `SyncService` vacía la cola en FIFO reenviando cada clave:
   el backend responde `200` si el primer envío sí llegó, sin duplicar el
   pedido. Los fallos transitorios se reintentan con backoff exponencial
   (2, 4, 8… hasta 30 s); los `4xx` definitivos quedan marcados con su error y
   no se reintentan solos. Solo hay un flush a la vez.

**Conectividad.** `connectivity_plus` informa de la red del dispositivo y un
probe `GET {API}/actuator/health` (timeout 2 s) decide si el backend responde.
Resultado: `online`, `offlineDevice` (sin red) o `backendUnavailable` (hay red
pero el backend no contesta). La UI muestra un estado distinto para cada caso.

**Sesión.** El JWT se restaura al arrancar sin red si no está expirado. Un `401`
del backend (salvo el login) dispara el cierre de sesión; el logout limpia el
dispositivo para que otro usuario no vea datos del anterior.

## Manejo de errores

- Toda la capa de datos traduce sus fallos a `AppException`:
  `NetworkException` (sin red/timeout), `ServerException` (5xx o respuesta
  inesperada), `UnauthorizedException` (401) y `RejectedException` (4xx de
  negocio, con el mensaje del servidor si lo hay).
- `mapDioException` y `mapHttpStatus` centralizan la traducción; la UI solo
  muestra `message` en español y ofrece reintento cuando aplica.
- No hay spinners infinitos: cada pantalla termina en datos, error o estado
  vacío. El checkout distingue confirmado, pendiente y rechazado.
- El logging HTTP redacta `Authorization`, cookies, API keys y parámetros
  sensibles; no registra cuerpos de petición ni de respuesta.
- La cola conserva el `last_error` de cada operación y el perfil muestra el
  último error de sincronización.

## Pruebas

### Pruebas automáticas (`flutter test`)

Resultado actual: **288 pruebas en verde** en 45 archivos, **sin red real**
(última ejecución registrada; cobertura de líneas global 92.3% y mínimo de 80%
exigido en CI). Los repositorios y servicios se prueban con dobles y SQLite se
ejecuta con `sqflite_common_ffi`; no hace falta backend, emulador ni
dispositivo.

```bash
cd src/mobile
flutter analyze
flutter test
```

Cobertura aproximada por área (conteo de casos declarados en `test/**` al
redactar este documento):

| Área | Casos |
|---|---|
| `app/` (arranque y router) | 11 |
| `core/` (conectividad, BD, errores, red, storage) | 38 |
| `data/` (DAOs, modelos, APIs, repositorios, sync) | 105 |
| `features/` (auth, carrito, catálogo, pedidos, perfil) | 134 |
| **Total** | **288** |

### Pruebas manuales en dispositivo (P01–P10)

**Estado: pendiente de ejecución en dispositivo.** La tabla siguiente resume
cada prueba; el procedimiento completo, los comandos y la columna de estado
están en [`docs/pruebas.md`](../../docs/pruebas.md).

| ID | Prueba | Resultado esperado | Estado |
|---|---|---|---|
| P01 | APK instalada y abierta | La app arranca en Android y se navegan las pantallas. | Pendiente de ejecución en dispositivo |
| P02 | Login y datos remotos | Login real y catálogo/pedidos traídos del Gateway. | Pendiente de ejecución en dispositivo |
| P03 | Modo avión | Banner «sin conexión»; la UI sigue navegable. | Pendiente de ejecución en dispositivo |
| P04 | Cierre y reapertura offline | Arranca y entra directo con la sesión restaurada. | Pendiente de ejecución en dispositivo |
| P05 | Datos guardados | Catálogo, producto, pedidos y Saga salen de SQLite. | Pendiente de ejecución en dispositivo |
| P06 | Operación con confirmación remota | Sin red el checkout queda «pendiente», nunca «creado». | Pendiente de ejecución en dispositivo |
| P07 | Reconexión y actualización | Al quitar el modo avión, sincroniza y refresca. | Pendiente de ejecución en dispositivo |
| P08 | Cambio en el servidor | Un cambio de stock/pedido se ve al refrescar. | Pendiente de ejecución en dispositivo |
| P09 | Backend detenido (con internet) | «Servidor no disponible»; la parte local sigue. | Pendiente de ejecución en dispositivo |
| P10 | Backend restablecido | La app se recupera sin reinstalar. | Pendiente de ejecución en dispositivo |

## Limitaciones y trabajo pendiente

- **Evidencias en dispositivo:** P01–P10 no se han ejecutado aquí; no hay
  capturas ni logs. La carpeta prevista es `docs/evidencias/mobile/`.
- **APK:** publicada en GitHub Releases (`mobile-v1.0.0`). Es debug (unos
  200 MB) y el permiso `INTERNET` solo está en el manifiesto de debug.
- **HTTP en claro:** el APK de pruebas (debug) permite tráfico en claro con
  `network_security_config` para hablar con el Gateway local; un build de
  release exigiría HTTPS.
- **Video de la entrega:** `PENDIENTE`; el guion está en
  [`docs/plan/guion-video-mobile.md`](../../docs/plan/guion-video-mobile.md).
- **PDF de entrega:** `PENDIENTE`.
- **Alcance offline:** la cola idempotente cubre la creación de pedidos; no hay
  resolución de conflictos más allá de la idempotencia del backend.
- El marcador de operaciones rechazadas vive en memoria: tras reiniciar la app
  se reintentan una vez.
- No hay notificaciones push ni SSE en la app (SSE es opcional en el plan).
- Solo Android: no se entregan versiones iOS ni de escritorio.
- `auth-service` crea un usuario demo; no hay registro de usuarios nuevos.
- No se persiguen garantías de reparto exacto ni métricas que no se hayan
  medido.

## Enlaces de la entrega

| Recurso | Enlace |
|---|---|
| APK (GitHub Releases) | [sdcc-ecommerce.apk](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/releases/latest/download/sdcc-ecommerce.apk) |
| Backend público (API Gateway) | [https://ecommerce-api.alissonreyes.me](https://ecommerce-api.alissonreyes.me/api/inventory) |
| Video demostrativo | `PENDIENTE` |
| PDF de entrega | `PENDIENTE` |

## Referencias

- [README raíz del proyecto](../../README.md)
- [Plan maestro móvil](../../pdd/plan/beyond-the-browser-flutter.md)
- [Índice del plan móvil y contratos](../../docs/plan/mobile/README.md)
- [Arquitectura móvil](../../docs/arquitectura.md) · [Pruebas](../../docs/pruebas.md)
- [Guion del video](../../docs/plan/guion-video-mobile.md)
- [`auth-service`](../auth-service/)
