# Guion del Video · Beyond the Browser (4 Integrantes · 7:20 min)

**Reto:** *Beyond the Browser: Flutter Offline-First sobre Microservicios Orientados a Eventos*  
**Duración total:** **7:20 minutos** (4 tramos equitativos de **1:50 min** cada uno).  
**Dispositivo de evidencia:** Infinix X6515 (Android) conectado al clúster Docker Compose vía Spring Cloud Gateway (`:8080`).

---

## Tramo 1 — Gino Bermúdez (`0:00 – 1:50`) · Arquitectura Móvil + Backend, Autenticación JWT y P01–P02

*[Pantalla: diagrama de integración Flutter → Gateway (`:8080`) → `auth-service` / `order-service` / `inventory-service` / `payment-service` / `fulfillment-service`, captura `P01-app-abierta.png` y login JWT.]*

> Hola, soy Gino Bermúdez. Presentamos la aplicación móvil en Flutter (*Beyond the Browser*) conectada a nuestra arquitectura de microservicios orientados a eventos.  
> La app se comunica exclusivamente con Spring Cloud Gateway en el puerto `8080`. Para autenticación (`auth-service`), implementamos `HttpAuthApi` con `Dio`: al hacer login (`POST /api/auth/login`), el token JWT se guarda en almacenamiento seguro (`SecureTokenStore`), nunca en SQLite, mientras que los datos no sensibles del perfil se cachean en `SharedPreferencesSessionPreferences`.  
> En las pruebas **P01 y P02** sobre el teléfono físico **Infinix X6515**, instalamos la APK (`adb install -r`), navegamos las 4 pestañas sin errores, iniciamos sesión con JWT real y cargamos el catálogo remoto de 5 productos desde `inventory-service`.

---

## Tramo 2 — Yandris Rivera (`1:50 – 3:40`) · Persistencia SQLite, Modo Offline y Restauración de Sesión (P03–P05)

*[Pantalla: esquema `AppDatabase` (`sdcc_mobile.db`), capturas `P05-catalogo-offline.png` y `P05-pedidos-offline.png`, y prueba `am force-stop` sin Wi-Fi.]*

> Hola, soy Yandris Rivera. Para operar sin conexión (*Offline-First*), `AppDatabase` gestiona 6 tablas locales en SQLite: `products`, `orders`, `order_items`, `sagas`, `pending_operations` y `sync_metadata`.  
> En **P03**, al cortar el Wi-Fi, la app detecta la pérdida de red y muestra el banner *"Sin conexión a internet. Mostrando los datos guardados"*, manteniendo el catálogo navegable.  
> En **P04**, cerramos la app por completo (`am force-stop`) y la abrimos sin red: `AuthController` valida localmente los *claims* del JWT (`exp`) y restaura la sesión directo sin pedir login.  
> En **P05**, comprobamos que tanto el catálogo como el historial de pedidos y la línea de tiempo de la Saga se leen íntegramente desde SQLite. Además, al cerrar sesión, `LocalSessionCleaner` limpia el token, `SharedPreferences` y todas las tablas locales.

---

## Tramo 3 — Alisson (`3:40 – 5:30`) · Carrito Offline, Cola Idempotente y Sincronización Automática (P06–P08)

*[Pantalla: flujo de `CartController` + `SharedPreferencesCartStorage`, checkout offline (`pending_operations`) y actualización de stock tras reconectar.]*

> Hola, soy Alisson. El carrito se persiste localmente en `SharedPreferencesCartStorage` para sobrevivir reinicios de la app.  
> En **P06**, realizamos un checkout completo sin conexión a internet: la app nunca miente diciendo que el pedido fue creado; en su lugar lo marca como **"Pendiente de sincronizar"**, conserva el carrito y guarda la operación en `pending_operations` con un `Idempotency-Key` único.  
> En **P07 y P08**, al reconectar el Wi-Fi, el sincronizador vacía la cola automáticamente enviando la petición con su `Idempotency-Key` para evitar duplicados. Al refrescar el catálogo, verificamos el cambio real en el servidor: el stock de `PROD-003` bajó de **100 a 99**.

---

## Tramo 4 — Andy (`5:30 – 7:20`) · Resiliencia ante Caída de Gateway, Incidencias Reales y Cierre (P09–P10)

*[Pantalla: capturas `P09-backend-caido-perfil.png` y `P10-recuperacion-sin-reinstalar.jpg`, y resumen de incidencias reales observadas.]*

> Hola, soy Andy. En **P09** probamos qué ocurre cuando hay red local pero `api-gateway` está detenido: la pantalla de Perfil distingue claramente el fallo mostrando *"Servidor no disponible — Hay red, pero el backend no responde"*, mientras el catálogo sigue sirviendo datos desde SQLite.  
> En **P10**, al levantar nuevamente `api-gateway` en la red LAN, la app recupera el estado `online` sin reinstalar, refresca el catálogo y sincroniza la operación pendiente (llevando `PROD-003` de 99 a 98).  
> Para cerrar, documentamos con honestidad dos incidencias reales observadas durante las pruebas: primero, una **compensación Saga** (`RELEASE_INVENTORY`) ante un *Read timed out* hacia inventario; y segundo, un `DEADLINE_EXCEEDED` (1500 ms) hacia `fulfillment-service` (gRPC) tras recrear el contenedor, resuelto al reiniciar `order-service` y confirmando el pedido `ORD-6C1E94D87194EC15332616FC` con Saga `Completada`. Muchas gracias.
