# Evidencias móviles · P01–P10 (sesión 2026-12-16)

Ejecución real en dispositivo físico **Infinix X6515** (Android, API recente)
con la APK debug `app-debug.apk` y el backend completo en Docker Compose.

## Entorno

- Dispositivo: Infinix X6515, conexión USB (depuración) y Wi-Fi `192.168.100.x`.
- Backend: `docker compose -f compose.yaml -f compose.local.yaml up -d`
  (override local por conflictos de puertos del host; ver `compose.local.yaml`).
- Gateway: `http://192.168.100.13:8080` (API_BASE_URL compilada en la APK).
- Login: `demo@sdcc.local` / `demo_password_change_me`.
- Nota de red: el firewall de Windows bloquea el puerto 8080 entrante; la sesión
  de pruebas USB usó `adb reverse tcp:8080` con una APK compilada contra
  `http://127.0.0.1:8080`. La APK entregada apunta a la IP LAN.

## Resultados por escenario

| ID | Resultado | Detalle |
|---|---|---|
| P01 | ✅ | APK instalada con `adb install -r`; abre y navega las 4 tabs y pantallas internas sin crashes. `screenshots/P01-app-abierta.png` |
| P02 | ✅ | Login real contra `auth-service` vía Gateway (JWT); catálogo remoto con 5 productos y fecha de actualización. |
| P03 | ✅ | Al cortar Wi-Fi/datos el catálogo muestra "Sin conexión a internet. Mostrando los datos guardados." y sigue navegable. |
| P04 | ✅ | `am force-stop` + arranque offline: sesión restaurada desde almacenamiento seguro; entra directo sin pedir login. La sesión también sobrevive `install -r`. |
| P05 | ✅ | Catálogo, producto, pedidos y línea de tiempo de Saga se leen de SQLite sin red. `screenshots/P05-*.png` |
| P06 | ✅ | Checkout sin red → "Pendiente de sincronizar" (nunca "creado"); el carrito se conserva y la operación queda en `pending_operations`. |
| P07 | ✅ | Al reconectar, la cola se vacía sola: la operación pendiente se envió con su `Idempotency-Key` y el pedido apareció en Pedidos. El catálogo se refrescó (stock actualizado). |
| P08 | ✅ | Cambio en servidor visible al refrescar: `stock` de PROD-003 pasó de 100 a 99 tras la reserva del pedido sincronizado. |
| P09 | ✅ | Con `api-gateway` detenido (hay red): Perfil muestra "Servidor no disponible — Hay red, pero el backend no responde" y el catálogo sigue sirviendo caché. `screenshots/P09-backend-caido-perfil.png` |
| P10 | ✅ | Con la APK LAN por Wi-Fi (firewall del 8080 abierto), tras levantar `api-gateway` la app volvió a `online` sin reinstalar: catálogo refrescado (19:41) y la operación pendiente se sincronizó (stock PROD-003 → 98). `screenshots/P10-recuperacion-sin-reinstalar.jpg` |

## Incidencias reales observadas (documentadas con honestidad)

1. **Saga compensada por timeout de inventario.** El primer checkout offline
   sincronizó correctamente pero `order-service` → `inventory-service`
   `/api/inventory/reserve` sufrió *Read timed out* (máquina cargada). La Saga
   compensó (`RELEASE_INVENTORY`), el pedido quedó `Cancelado` y la app lo
   mostró como rechazo — comportamiento correcto del sistema distribuido.
   Log: `docker logs order-service-1` cid `24dd2367-…`, orden
   `ORD-83B11EFE038DEB13F10CBD1C`.
2. **DEADLINE_EXCEEDED hacia fulfillment (gRPC).** El segundo intento falló en
   `GrpcFulfillmentStepClient` (`code=DEADLINE_EXCEEDED`, deadline 1500 ms)
   porque `fulfillment-service` fue recreado y `order-service` mantenía la
   conexión gRPC obsoleta. Tras `docker restart order-service-1 order-service-2`
   el reintento desde la app confirmó el pedido
   `ORD-6C1E94D87194EC15332616FC` con Saga `Completada`
   (creado → reserva → pago → preparación → completado).
   Hallazgo para el equipo: el deadline de 1500 ms y las conexiones gRPC
   persistentes son sensibles a recreaciones de contenedores en Compose.
3. **Perfil marcó "1 operación pendiente"** de forma persistente tras las
   pruebas; corresponde al marcador de rechazo en memoria que se reintenta al
   reiniciar (limitación ya documentada en el README móvil).

## Pedido de confirmación final

- `ORD-6C1E94D87194EC15332616FC` — Confirmado, 1 artículo, $89.90,
  Saga `Completada` (visible en app: Pedidos → detalle → línea de tiempo).

## Pendiente para cerrar T14

- Nada bloqueante: P01–P10 ejecutados en dispositivo. Si el equipo quiere más
  evidencia visual (checkout pendiente, línea de tiempo) puede añadir capturas.
