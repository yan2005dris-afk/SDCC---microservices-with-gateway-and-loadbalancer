# Pruebas de SDCC Móvil

Documento de pruebas de la app Flutter del reto **Beyond the Browser**.
Complementa el [README de la app](../src/mobile/README.md), la
[arquitectura](arquitectura.md) y el [guion del video](plan/guion-video-mobile.md).

> **Honestidad de las evidencias:** ninguna prueba P01–P10 se ha ejecutado en un
> dispositivo Android para este documento y no hay capturas ni logs. Todas las
> filas dicen «pendiente de ejecución en dispositivo»; no se inventan
> resultados. Las pruebas automatizadas sí tienen resultado y se detallan más
> abajo.

## 1. Entorno de prueba

| Elemento | Valor |
|---|---|
| Dispositivo | Teléfono o emulador Android con la APK debug instalada. |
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

Si Android bloquea el HTTP en claro hacia el Gateway de demo, hace falta servir
por HTTPS o un `network_security_config` acotado al host de demo (ver las
limitaciones del [README](../src/mobile/README.md)).

## 2. Pruebas manuales P01–P10

**Estado de todas: pendiente de ejecución en dispositivo.** Los responsables
son la propuesta del plan (W1–W4); se pueden intercambiar.

| ID | Prueba | Procedimiento | Resultado esperado | Responsable | Estado |
|---|---|---|---|---|---|
| **P01** | APK instalada y abierta | 1. `adb install -r app-debug.apk`.<br>2. Abrir SDCC Mobile desde el launcher.<br>3. Recorrer las tabs y abrir producto, carrito, checkout, pedidos y perfil. | La app arranca sin servidor de desarrollo y sin cierre inesperado; se navegan al menos cinco pantallas distintas. | W1 (Yandris) | Pendiente de ejecución en dispositivo |
| **P02** | Login y datos remotos | 1. Backend arriba.<br>2. Iniciar sesión con el usuario demo.<br>3. Abrir catálogo y pedidos y refrescar.<br>4. Reiniciar la app y comprobar que la sesión persiste.<br>5. Revisar que los logs no muestren el token. | Login correcto; catálogo y pedidos vienen del Gateway y se guardan; origen remoto y fecha de actualización visibles; token persistido solo en almacenamiento seguro. | W2 (Gino) | Pendiente de ejecución en dispositivo |
| **P03** | Modo avión | 1. Con datos ya cargados, activar modo avión.<br>2. Esperar la comprobación de conectividad.<br>3. Navegar por catálogo, pedidos y perfil. | Banner/estado «Sin conexión» (`offlineDevice`); la UI sigue navegable y muestra la caché; sin spinner infinito ni cierre. | W2 (Gino) | Pendiente de ejecución en dispositivo |
| **P04** | Cierre y reapertura offline | 1. En modo avión, cerrar del todo la app (`adb shell am force-stop com.example.sdcc_mobile`).<br>2. Reabrirla sin desactivar el modo avión. | Arranca en frío leyendo SQLite; si el JWT no expiró entra directo a la app (sesión restaurada), sin exigir red. | W1 (Yandris) | Pendiente de ejecución en dispositivo |
| **P05** | Datos guardados | 1. En modo avión, entrar a catálogo.<br>2. Abrir un producto.<br>3. Ir a pedidos y abrir un pedido.<br>4. Consultar su Saga. | Se ven los mismos datos que se cargaron con red, con fecha de última sincronización; la ausencia de red no produce listas vacías falsas. | W3 (Allison) | Pendiente de ejecución en dispositivo |
| **P06** | Operación con confirmación remota | 1. En modo avión, agregar un producto al carrito.<br>2. Confirmar el checkout.<br>3. Observar el resultado y el contador de pendientes en perfil. | El resultado dice «pendiente de sincronizar», nunca «pedido creado»; el carrito no se vacía como si hubiera éxito; la operación aparece en la cola con su clave de idempotencia. | W4 (Andy) | Pendiente de ejecución en dispositivo |
| **P07** | Reconexión y actualización | 1. Desactivar el modo avión.<br>2. Esperar el probe y la sincronización automática.<br>3. Comprobar que la cola baja a cero.<br>4. Consultar los pedidos del backend.<br>5. Refrescar catálogo y pedidos en la app. | Vuelve a `online`; la cola se vacía una sola vez; el pedido pendiente se crea exactamente una vez (sin duplicados); los datos se actualizan. | W4 (Andy) | Pendiente de ejecución en dispositivo |
| **P08** | Cambio en el servidor | 1. Con backend y red, reponer stock: `curl -X PUT http://<IP>:8080/api/inventory/PROD-001/stock -H 'Content-Type: application/json' -d '{"quantity":5}'` (o crear un pedido nuevo).<br>2. Refrescar en la app.<br>3. Abrir el producto o el historial. | El cambio hecho en el servidor se refleja en la app tras el refresco y la caché local queda actualizada. | W3 (Allison) | Pendiente de ejecución en dispositivo |
| **P09** | Backend detenido (con internet) | 1. Mantener wifi/datos activos.<br>2. Detener el Gateway: `docker compose stop api-gateway` (desde la raíz).<br>3. Esperar el probe y navegar.<br>4. Intentar una lectura o un checkout. | Estado «Servidor no disponible» (`backendUnavailable`), distinto de «Sin conexión»; la parte local sigue navegable; los errores son accionables y no hay cierre ni spinner infinito. | W4 (Andy) | Pendiente de ejecución en dispositivo |
| **P10** | Backend restablecido | 1. `docker compose start api-gateway`.<br>2. Esperar a que esté sano.<br>3. Refrescar o esperar el probe en la app.<br>4. Comprobar que la cola pendiente se sincroniza. | La app se recupera sin reinstalar: vuelve a `online`, refresca datos y sincroniza lo pendiente. | W4 (Andy) | Pendiente de ejecución en dispositivo |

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

**Resultado actual: 245 pruebas en verde, en 38 archivos, sin red real**
(última ejecución registrada al redactar este documento; la suite puede seguir
creciendo). Los repositorios usan dobles y SQLite se ejecuta con
`sqflite_common_ffi`; no hace falta backend, emulador ni dispositivo. El conteo
coincidía con los casos declarados en `test/**` en ese momento.

| Área | Archivos | Casos |
|---|---|---|
| `test/app/` (arranque y router) | 2 | 11 |
| `test/core/` (conectividad, BD, errores, red) | 6 | 35 |
| `test/data/` (DAOs, modelos, APIs, repositorios, sync) | 11 | 89 |
| `test/features/` (auth, carrito, catálogo, pedidos, perfil) | 19 | 110 |
| **Total** | **38** | **245** |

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
Android ni demuestran el comportamiento en un dispositivo. No sustituyen a
P01–P10.

## 4. Evidencias

La evidencia en dispositivo está **PENDIENTE**. Cuando exista se guardará en
`docs/evidencias/mobile/` con nombres como:

```text
P01-apk-abierta.png
P02-login-remoto.png
P03-modo-avion.png
P04-arranque-offline.png
P05-datos-guardados.png
P06-checkout-pendiente.png
P07-sync-reconexion.log
P08-cambio-servidor.png
P09-backend-caido.png
P10-backend-restablecido.png
```

| Evidencia | Estado |
|---|---|
| Capturas y logs de P01–P10 | PENDIENTE |
| Enlace al APK probado | PENDIENTE |
| Video de la demo (P01–P10) | PENDIENTE |
