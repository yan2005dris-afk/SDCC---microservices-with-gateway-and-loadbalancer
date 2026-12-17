# Guion del video · SDCC Móvil

Video de entrega del reto **Beyond the Browser**: demo real de la app Android
Flutter offline-first en 5–8 minutos.

- **Duración objetivo:** 7 min 30 s (mínimo 5, máximo 8).
- **Participantes:** Yandris Rivera Torres, Gino Bermúdez, Alisson Reyes y
  Andy Alejandro. El reparto por bloques sigue la propuesta W1–W4 y se puede
  intercambiar.
- **Formato:** grabación de pantalla del teléfono (APK real) combinada con planos
  de la laptop (backend, terminal y SQLite cuando se explique).
- **Enlace del video:** `PENDIENTE` (se publicará cuando esté grabado y subido).
- **Documentos de apoyo:** [README de la app](../../src/mobile/README.md) ·
  [Arquitectura](../arquitectura.md) · [Pruebas](../pruebas.md).

> Regla de honestidad: nada de montajes que simulen éxito. Si una operación
> falla en vivo, se muestra el error real, se explica y se continúa. Las
> pruebas P01–P10 siguen **pendientes de ejecución en dispositivo** hasta que
> se graben.

## 1. Reparto y bloques

| Tiempo | Bloque | Responsable | Plano principal |
|---|---|---|---|
| 0:00–0:30 | Presentación | Yandris | Cámara/teléfono con la app abierta. |
| 0:30–1:20 | Arquitectura | Yandris | Laptop: diagrama de `docs/arquitectura.md`. |
| 1:20–2:05 | APK y login | Gino | Teléfono: instalar/abrir, login real. |
| 2:05–2:50 | Consumo remoto | Gino | Teléfono + logs del Gateway. |
| 2:50–3:35 | Almacenamiento local | Alisson | Teléfono + consulta a SQLite. |
| 3:35–4:35 | Modo avión, cierre y reapertura, datos guardados | Alisson | Teléfono: modo avión, force stop, reapertura. |
| 4:35–5:25 | Checkout offline | Andy | Teléfono: carrito y resultado pendiente. |
| 5:25–6:05 | Reconexión y sincronización | Andy | Teléfono + terminal del backend. |
| 6:05–6:55 | Backend caído y recuperación | Andy / Gino | Teléfono + `docker compose stop/start`. |
| 6:55–7:25 | Conclusiones y dificultades | Todos | Cámara o pantalla final. |
| 7:25–7:30 | Cierre y enlaces | Yandris | Tarjeta final. |

## 2. Antes de grabar

1. **Backend sano:** `docker compose up -d --build --wait --wait-timeout 300`
   y `docker compose ps` sin servicios en error.
2. **APK instalada** apuntando a la laptop:
   `flutter build apk --debug --dart-define=API_BASE_URL=http://<IP-LAN>:8080`
   y `adb install -r build/app/outputs/flutter-apk/app-debug.apk`.
3. **Datos de partida:** login con el usuario demo, abrir catálogo y pedidos
   una vez. Dejar al menos un pedido en el historial.
4. **Estado limpio para el arranque offline:** decidir si se graba P04 con la
   sesión ya iniciada (recomendado) o desde cero; si se limpia,
   `adb shell pm clear com.example.sdcc_mobile` obliga a repetir el login.
5. **Sin distracciones:** modo no molestar, notificaciones ocultas y brillo alto.
6. **Sin secretos en pantalla:** cerrar `.env`, terminales con el token,
   correos personales y cualquier credencial real.
7. **Ensayo cronometrado:** una pasada completa para ajustar tiempos; repetir
   solo los tramos que fallen, no falsear resultados.
8. **Grabación:** grabadora de pantalla del teléfono con voz, o
   `adb shell screenrecord --time-limit 480 /sdcard/sdcc-mobile.mp4` y
   `adb pull /sdcard/sdcc-mobile.mp4`; la laptop se graba aparte.

## 3. Guion detallado

### 0:00–0:30 · Presentación (Yandris)

- **Objetivo:** contextualizar en una frase.
- **Plano:** teléfono con la app abierta en el catálogo.
- **Narración sugerida:** «Este es SDCC Móvil, la app Android del reto Beyond
  the Browser: Flutter, SQLite y una cola idempotente sobre el sistema
  distribuido de la asignatura. En este video mostramos la APK real, el
  consumo remoto, el modo offline y la recuperación.»
- **Señal visible:** nombre de la app y pantalla principal.

### 0:30–1:20 · Arquitectura (Yandris)

- **Objetivo:** explicar el dibujo sin leer el documento.
- **Plano:** laptop con el diagrama Mermaid de
  [`docs/arquitectura.md`](../arquitectura.md) y, si se puede, el de
  `docs/architecture/architecture.html` del backend.
- **Puntos:** app Flutter → SQLite local para la UI; `dio` → Gateway; el
  Gateway enruta a `auth-service`, pedidos e inventario; la cola de pendientes
  guarda la `Idempotency-Key` hasta que el backend confirma.
- **Señal visible:** capas «presentación → estado → repositorios → SQLite /
  Gateway» y los tres estados de conectividad.

### 1:20–2:05 · APK y login (Gino)

- **Objetivo:** demostrar que es una APK instalada, no una web ni un servidor de
  desarrollo.
- **Planos:**
  1. Teléfono con el icono de SDCC Mobile.
  2. Apertura de la app: pantalla de login.
  3. Login con el usuario demo (contraseña oculta).
  4. Entrada al catálogo.
- **Señal visible:** la app instalada abre sin `flutter run` y la sesión entra
  al catálogo.
- **Si falla:** mostrar el mensaje real de error (credenciales o backend) y
  explicar la causa antes de reintentar.

### 2:05–2:50 · Consumo remoto (Gino)

- **Objetivo:** probar que hay datos del Gateway, no solo de ejemplo.
- **Planos:**
  1. Catálogo con productos e indicador de última actualización.
  2. Refresco manual.
  3. Pedidos con un pedido real.
  4. Terminal: `docker compose logs --since 2m api-gateway` (o el log del
     servicio) mostrando peticiones.
- **Señal visible:** productos del inventario real y la fecha de sincronización;
  peticiones en el log.
- **Ojo:** no mostrar el token ni cabeceras `Authorization` completas.

### 2:50–3:35 · Almacenamiento local (Alisson)

- **Objetivo:** explicar que SQLite es la fuente de la UI.
- **Plano:** teléfono y, si se graba la laptop, una consulta de solo lectura:
  `adb shell run-as com.example.sdcc_mobile sqlite3 databases/sdcc_mobile.db '.tables'`
  (si el binario `sqlite3` existe en el dispositivo); si no, mostrar el esquema
  en `src/mobile/lib/core/db/app_database.dart`.
- **Puntos:** tablas `products`, `orders`, `order_items`, `sagas`,
  `pending_operations` y `sync_metadata`; el token **no** está ahí, vive en el
  almacenamiento seguro. La lectura emite primero la caché y luego refresca.
- **Señal visible:** tablas con filas y el token ausente.

### 3:35–4:35 · Modo avión, cierre y reapertura, datos guardados (Alisson)

- **Objetivo:** el corazón del reto offline-first.
- **Planos:**
  1. Activar modo avión.
  2. Volver a la app: banner/estado «Sin conexión».
  3. Forzar el cierre (`adb shell am force-stop com.example.sdcc_mobile` o
     deslizar fuera de recientes).
  4. Reabrir: la app arranca y entra directa con la sesión restaurada.
  5. Navegar catálogo → producto → pedidos → detalle/Saga.
- **Señal visible:** el estado distingue `offlineDevice`; los datos guardados
  aparecen con su fecha; no hay spinner infinito.
- **Puntos:** el JWT se restaura sin red si no expiró; el modo avión no vacía
  SQLite.

### 4:35–5:25 · Checkout offline (Andy)

- **Objetivo:** demostrar que no hay falsos éxitos.
- **Planos:**
  1. Con modo avión, agregar un producto al carrito.
  2. Ir al checkout y confirmar.
  3. Mostrar el resultado «pendiente de sincronizar» (nunca «creado»).
  4. Abrir perfil: contador de pendientes y «Sincronizar ahora».
- **Señal visible:** mensaje pendiente, operación en la cola y carrito no
  vaciado como si hubiera éxito.
- **Puntos:** se generó una `Idempotency-Key` y se conserva para el reintento.

### 5:25–6:05 · Reconexión y sincronización (Andy)

- **Objetivo:** cerrar el ciclo de escritura offline.
- **Planos:**
  1. Desactivar modo avión.
  2. Esperar el probe: estado «En línea».
  3. Perfil: pendientes → 0 (o «Sincronizando…» y luego 0).
  4. Terminal: `curl -s http://localhost:8080/api/orders` para enseñar que el
     pedido aparece **una sola vez** (comparar el total antes y después).
- **Señal visible:** la cola se vacía y no hay pedido duplicado.
- **Si falla:** enseñar el error real de `last_error` y el estado de la cola;
  no forzar el éxito.

### 6:05–6:55 · Backend caído y recuperación (Andy / Gino)

- **Objetivo:** distinguir «sin red» de «servidor caído» y recuperarse.
- **Planos:**
  1. Con wifi activo, en la laptop: `docker compose stop api-gateway`.
  2. En la app: estado «Servidor no disponible» (no «Sin conexión»); la parte
     local sigue navegable.
  3. Intentar una lectura: mensaje de error accionable, sin cierre.
  4. `docker compose start api-gateway` y esperar salud.
  5. En la app: volver a «En línea» y refrescar.
- **Señal visible:** los dos estados diferentes y la recuperación sin
  reinstalar.
- **Puntos:** el probe es `GET /actuator/health` con timeout de 2 s.

### 6:55–7:25 · Conclusiones y dificultades (todos)

- **Objetivo:** cerrar con lo aprendido, sin prometer lo no medido.
- **Puntos sugeridos:**
  - Dificultad: sincronizar la UI con SQLite y con el remoto sin falsos éxitos.
  - Dificultad: distinguir red del dispositivo de backend caído.
  - Dificultad: sesión segura y borrado de datos al cerrar sesión.
  - Límites: solo Android, APK debug, cola limitada a la creación de pedidos y
    P01–P10 pendientes de evidencia en dispositivo hasta la grabación.
- **Señal visible:** el equipo entero en cámara o nombres en pantalla.

### 7:25–7:30 · Cierre (Yandris)

- Repositorio, APK y video con enlaces `PENDIENTE` hasta que existan; tarjeta
  final con el nombre del proyecto.

## 4. Planos obligatorios de la demo (checklist)

- [ ] APK instalada y abierta en Android real.
- [ ] Login real y consumo remoto del Gateway.
- [ ] Almacenamiento local explicado con las tablas de SQLite.
- [ ] Modo avión mostrado en la barra del teléfono.
- [ ] Cierre forzado y reapertura offline.
- [ ] Consulta de datos guardados offline.
- [ ] Checkout offline con resultado pendiente.
- [ ] Reconexión: sincronización y ausencia de duplicados.
- [ ] Backend detenido con internet: «Servidor no disponible».
- [ ] Backend restablecido: recuperación.
- [ ] Conclusiones y dificultades.
- [ ] Enlaces a APK/video/PDF solo si existen y se verificaron en ventana
      privada.

## 5. Comandos de apoyo para las tomas

```bash
# IP de la laptop para API_BASE_URL
hostname -I

# APK apuntando al Gateway de la LAN
cd src/mobile
flutter build apk --debug --dart-define=API_BASE_URL=http://<IP-LAN>:8080
adb install -r build/app/outputs/flutter-apk/app-debug.apk

# Cierre forzado para la prueba offline
adb shell am force-stop com.example.sdcc_mobile

# Backend caído / restablecido (raíz del repo)
docker compose stop api-gateway
docker compose start api-gateway
docker compose ps api-gateway

# Pedidos del backend (para comparar antes/después de la sync)
curl -s http://localhost:8080/api/orders
```

No usar `docker compose down -v` durante la grabación: borra los volúmenes.

## 6. Postproducción y publicación

1. Cortar pausas largas sin falsear resultados; mantener los tiempos reales.
2. Subtítulos en español y nombres de los cuatro integrantes.
3. Duración final entre 5 y 8 minutos.
4. Subir a la plataforma autorizada por el equipo con permiso de visualización.
5. Probar el enlace en ventana privada.
6. Sustituir `PENDIENTE` por el enlace verificado en este guion, en el
   [README de la app](../../src/mobile/README.md) y en el PDF de entrega.
