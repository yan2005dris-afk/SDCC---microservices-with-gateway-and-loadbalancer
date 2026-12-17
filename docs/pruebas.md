# Pruebas de SDCC Móvil

Documento de pruebas de la app Flutter del reto **Beyond the Browser**.
Complementa el [README de la app](../src/mobile/README.md), la
[arquitectura](arquitectura.md) y el [guion del video](plan/guion-video-mobile.md).

> **Estado de las evidencias:** P01–P10 **se ejecutaron** el 2026-12-16 en un
> dispositivo físico Infinix X6515 contra el clúster completo en Docker
> Compose, con resultado **10/10 PASS**. Entorno, detalle e incidencias en
> [`evidencias/mobile/README.md`](evidencias/mobile/README.md). Las pruebas
> automatizadas se detallan más abajo.

## 1. Entorno de prueba

| Elemento | Valor |
|---|---|
| Dispositivo | Infinix X6515 (Android, físico) con la APK debug instalada; USB (depuración) y Wi-Fi. |
| Backend | Stack de `compose.yaml` en la laptop: Gateway `:8080`, `auth-service` `:8085`, pedidos, inventario, PostgreSQL. |
| URL de la app | `API_BASE_URL=http://<IP-de-la-laptop>:8080` (emulador: `http://10.0.2.2:8080`). |
| Usuario demo | `demo@sdcc.local` / `demo_password_change_me` (valores ficticios de `.env.example`, cambiables por entorno). |
| Preparación | Levantar el backend, instalar la APK, hacer login y abrir catálogo y pedidos una vez para poblar SQLite. |

Comandos de preparación:

```bash
# Backend (raíz del repo)
test -e .env || cp .env.example .env
docker compose up -d --build --wait --wait-timeout 300
docker compose ps

# App
cd src/mobile
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

El HTTP en claro hacia el Gateway de demo ya está permitido: el manifiesto de
debug declara `network_security_config` (`cleartextTrafficPermitted="true"`).
Un build de release seguiría exigiendo HTTPS (ver las limitaciones del
[README](../src/mobile/README.md)).

## 2. Pruebas manuales P01–P10

**Estado: ejecutadas el 2026-12-16 en Infinix X6515, 10/10 PASS.** Los
responsables son la propuesta del plan (W1–W4).

| ID | Prueba | Procedimiento | Resultado esperado | Responsable | Estado |
|---|---|---|---|---|---|
| **P01** | APK instalada y abierta | 1. `adb install -r app-debug.apk`.<br>2. Abrir SDCC Mobile desde el launcher.<br>3. Recorrer las tabs y abrir producto, carrito, checkout, pedidos y perfil. | La app arranca sin servidor de desarrollo y sin cierre inesperado; se navegan al menos cinco pantallas distintas. | W1 (Yandris) | ✅ PASS (2026-12-16). APK instalada con `adb install -r`; 4 tabs sin crashes. [captura](evidencias/mobile/screenshots/P01-app-abierta.png) |
| **P02** | Login y datos remotos | 1. Backend arriba.<br>2. Iniciar sesión con el usuario demo.<br>3. Abrir catálogo y pedidos y refrescar.<br>4. Reiniciar la app y comprobar que la sesión persiste.<br>5. Revisar que los logs no muestren el token. | Login correcto; catálogo y pedidos vienen del Gateway y se guardan; origen remoto y fecha de actualización visibles; token persistido solo en almacenamiento seguro. | W2 (Gino) | ✅ PASS (2026-12-16). Login JWT vía Gateway; catálogo remoto con 5 productos. |
| **P03** | Modo avión | 1. Con datos ya cargados, activar modo avión.<br>2. Esperar la comprobación de conectividad.<br>3. Navegar por catálogo, pedidos y perfil. | Banner/estado «Sin conexión» (`offlineDevice`); la UI sigue navegable y muestra la caché; sin spinner infinito ni cierre. | W2 (Gino) | ✅ PASS (2026-12-16). Banner «Sin conexión a internet. Mostrando los datos guardados.» |
| **P04** | Cierre y reapertura offline | 1. En modo avión, cerrar del todo la app (`adb shell am force-stop com.example.sdcc_mobile`).<br>2. Reabrirla sin desactivar el modo avión. | Arranca en frío leyendo SQLite; si el JWT no expiró entra directo a la app (sesión restaurada), sin exigir red. | W1 (Yandris) | ✅ PASS (2026-12-16). `am force-stop` + arranque sin red: entra sin pedir login. |
| **P05** | Datos guardados | 1. En modo avión, entrar a catálogo.<br>2. Abrir un producto.<br>3. Ir a pedidos y abrir un pedido.<br>4. Consultar su Saga. | Se ven los mismos datos que se cargaron con red, con fecha de última sincronización; la ausencia de red no produce listas vacías falsas. | W3 (Alisson) | ✅ PASS (2026-12-16). Catálogo, pedidos y Saga desde SQLite. [catálogo](evidencias/mobile/screenshots/P05-catalogo-offline.png) · [pedidos](evidencias/mobile/screenshots/P05-pedidos-offline.png) |
| **P06** | Operación con confirmación remota | 1. En modo avión, agregar un producto al carrito.<br>2. Confirmar el checkout.<br>3. Observar el resultado y el contador de pendientes en perfil. | El resultado dice «pendiente de sincronizar», nunca «pedido creado»; el carrito no se vacía como si hubiera éxito; la operación aparece en la cola con su clave de idempotencia. | W4 (Andy) | ✅ PASS (2026-12-16). «Pendiente de sincronizar»; operación en `pending_operations`. |
| **P07** | Reconexión y actualización | 1. Desactivar el modo avión.<br>2. Esperar el probe y la sincronización automática.<br>3. Comprobar que la cola baja a cero.<br>4. Consultar los pedidos del backend.<br>5. Refrescar catálogo y pedidos en la app. | Vuelve a `online`; la cola se vacía una sola vez; el pedido pendiente se crea exactamente una vez (sin duplicados); los datos se actualizan. | W4 (Andy) | ✅ PASS (2026-12-16). Cola vaciada sola con su `Idempotency-Key`; stock actualizado. |
| **P08** | Cambio en el servidor | 1. Con backend y red, reponer stock: `curl -X PUT http://<IP>:8080/api/inventory/PROD-001/stock -H 'Content-Type: application/json' -d '{"quantity":5}'` (o crear un pedido nuevo).<br>2. Refrescar en la app.<br>3. Abrir el producto o el historial. | El cambio hecho en el servidor se refleja en la app tras el refresco y la caché local queda actualizada. | W3 (Alisson) | ✅ PASS (2026-12-16). Stock de PROD-003: 100 → 99 tras sincronizar. |
| **P09** | Backend detenido (con internet) | 1. Mantener wifi/datos activos.<br>2. Detener el Gateway: `docker compose stop api-gateway` (desde la raíz).<br>3. Esperar el probe y navegar.<br>4. Intentar una lectura o un checkout. | Estado «Servidor no disponible» (`backendUnavailable`), distinto de «Sin conexión»; la parte local sigue navegable; los errores son accionables y no hay cierre ni spinner infinito. | W4 (Andy) | ✅ PASS (2026-12-16). Perfil: «Servidor no disponible»; catálogo sirve caché. [captura](evidencias/mobile/screenshots/P09-backend-caido-perfil.png) |
| **P10** | Backend restablecido | 1. `docker compose start api-gateway`.<br>2. Esperar a que esté sano.<br>3. Refrescar o esperar el probe en la app.<br>4. Comprobar que la cola pendiente se sincroniza. | La app se recupera sin reinstalar: vuelve a `online`, refresca datos y sincroniza lo pendiente. | W4 (Andy) | ✅ PASS (2026-12-16). Vuelve a `online` sin reinstalar y sincroniza (PROD-003 → 98). [captura](evidencias/mobile/screenshots/P10-recuperacion-sin-reinstalar.jpg) |

Notas:

- No usar `docker compose down -v` durante las pruebas: borraría los volúmenes.
- Para P09/P10, detener el Gateway es lo que hace fallar el probe
  `GET /actuator/health`; detener solo un servicio de negocio puede seguir dando
  Gateway sano con respuestas `5xx`.
- Los correos y datos de cliente son ficticios (`example.invalid`).

## 3. Pruebas automatizadas (resultado actual)

Comando:

```bash
cd src/mobile
flutter analyze
flutter test
```

**Resultado actual: 288 pruebas en verde, en 45 archivos, sin red real**
(última ejecución registrada; cobertura de líneas global 92.3%). Los
repositorios usan dobles y SQLite se ejecuta con `sqflite_common_ffi`; no hace
falta backend, emulador ni dispositivo. El CI exige un mínimo de 80% de
cobertura.

| Área | Archivos | Casos |
|---|---|---|
| `test/app/` (arranque y router) | 2 | 11 |
| `test/core/` (conectividad, BD, errores, red, storage) | 7 | 38 |
| `test/data/` (DAOs, modelos, APIs, repositorios, sync) | 15 | 105 |
| `test/features/` (auth, carrito, catálogo, pedidos, perfil) | 21 | 134 |
| **Total** | **45** | **288** |

Qué cubren, entre otras cosas:

- DAOs sobre SQLite real en memoria (`sqflite_common_ffi`): reemplazo
  transaccional, upserts, cola FIFO, metadatos de sync.
- Repositorios con remoto falso: caché primero, refresco correcto y
  conservación de la caché cuando falla.
- Cola idempotente: doble envío con la misma clave = un solo pedido, backoff,
  rechazo definitivo y un único flush.
- Máquina de estados de conectividad y probe del backend con dobles.
- Mapeo de errores HTTP a `AppException`.
- Widgets: login con error, banner offline, catálogo con estados, carrito,
  checkout confirmado/pendiente/rechazado, pedidos y perfil.

**Límites:** estas pruebas no encienden una red real, no usan el Keystore de
Android ni demuestran el comportamiento en un dispositivo. Por eso se
complementan con P01–P10 en dispositivo (sección 2).

## 4. Evidencias

La evidencia en dispositivo **ya existe** y está en
[`docs/evidencias/mobile/`](evidencias/mobile/):

```text
evidencias/mobile/README.md                          # entorno, resultados e incidencias
evidencias/mobile/screenshots/P01-app-abierta.png
evidencias/mobile/screenshots/P05-catalogo-offline.png
evidencias/mobile/screenshots/P05-pedidos-offline.png
evidencias/mobile/screenshots/P09-backend-caido-perfil.png
evidencias/mobile/screenshots/P10-recuperacion-sin-reinstalar.jpg
```

| Evidencia | Estado |
|---|---|
| Resultados y capturas de P01–P10 | ✅ Realizado (2026-12-16) — [evidencias/mobile/README.md](evidencias/mobile/README.md) |
| Enlace al APK | ✅ Realizado — [sdcc-ecommerce.apk](https://github.com/yan2005dris-afk/SDCC---microservices-with-gateway-and-loadbalancer/releases/latest/download/sdcc-ecommerce.apk) (release `mobile-v1.0.0`) |
| Video de la demo (P01–P10) | PENDIENTE |
