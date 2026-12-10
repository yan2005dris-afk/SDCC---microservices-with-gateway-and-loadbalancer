# Task: App móvil Flutter offline-first (reto Beyond the Browser)

Slug: beyond-the-browser-flutter
Status: active
Date: 2026-12-10

## Context

El reto **Beyond the Browser** pide una aplicación móvil instalable (APK Android
obligatoria) con al menos cinco pantallas, autenticación, integración con
servicios remotos, persistencia local y funcionamiento offline-first: arranque
sin conexión tras una inicialización, lectura de datos ya descargados y,
opcionalmente, escritura offline con sincronización. Se elige **Flutter**
(Ruta A) por interés del equipo en aprender una tecnología nueva; el backend
distribuido existente (Gateway, pedidos, inventario, pagos, fulfillment,
RabbitMQ, PostgreSQL replicado) se reutiliza y se añade un `auth-service`.

## Specs

S1. Proyecto Flutter en `src/mobile/` que compila una APK instalable desde CI (RF01, RNF11).
S2. Navegación con al menos cinco pantallas conectadas por un shell de tabs y stacks (RF02).
S3. Login/logout contra `auth-service` con JWT en almacenamiento seguro y limpieza de datos locales al cerrar sesión (RF03, RF12, RNF07).
S4. Integración remota real por el Gateway: consultas de catálogo, pedidos y Saga, y al menos una escritura (crear pedido) (RF04).
S5. Persistencia local en SQLite de catálogo, pedidos, ítems y Sagas, con fecha de última actualización por recurso (RF05, RF10).
S6. Arranque sin conexión tras la primera inicialización y consulta offline de listados y detalles (RF06, RF07, Niveles 1 y 2).
S7. Estado de conectividad que distingue «sin red» de «backend no disponible» y permite actualizar al reconectar, manual o automáticamente (RF08, RF09).
S8. Degradación controlada y cola de escritura offline idempotente que nunca reporta éxito sin confirmación del servidor (RF11, Nivel 3).
S9. Resiliencia: timeouts finitos, mensajes de error claros, sin pantallas en blanco, cierres inesperados ni cargas indefinidas (RNF02, RNF06).
S10. Seguridad y observabilidad: token protegido, sin secretos en el repositorio y logs sin datos sensibles (RNF07, RNF10).
S11. Pruebas de supervivencia P01–P10 del reto ejecutadas con evidencia (capturas/logs).
S12. Entrega: APK en GitHub Releases, README completo, PDF con enlaces públicos y video de demostración (5–8 min).

## Tasks

- [ ] T1 (W1): Scaffold de `src/mobile/` (Flutter estable) con estructura por capas, tema Material 3 y `go_router`.
- [ ] T2 (W1): Workflow de CI de Flutter (`analyze`, `test`, `build apk`) y publicación del APK en un Release.
- [ ] T3 (W2): `auth-service` (Spring Boot + JWT) con Dockerfile, servicio en Compose y ruta en el Gateway.
- [ ] T4 (W1): Núcleo de la app: configuración por `--dart-define`, cliente `dio`, almacenamiento seguro, conectividad y base SQLite.
- [ ] T5 (W3): Modelos y DAOs locales (productos, pedidos, ítems, Sagas, operaciones pendientes, metadatos de sincronización).
- [ ] T6 (W3/W4): Repositorios offline-first (caché local primero, refresco remoto en segundo plano) y cola de escritura pendiente.
- [ ] T7 (W2): Login, sesión persistida y logout con limpieza de datos.
- [ ] T8 (W3): Catálogo con búsqueda, detalle de producto y «última actualización».
- [ ] T9 (W4): Carrito, checkout online y confirmación (éxito, pendiente, fallo).
- [ ] T10 (W3): Historial de pedidos y detalle de la Saga.
- [ ] T11 (W2): Perfil: conectividad, última sincronización, operaciones pendientes y cierre de sesión.
- [ ] T12 (W4): Sincronización automática al recuperar la conexión con reintentos idempotentes.
- [ ] T13 (Todos): Pruebas unitarias (repositorios, cola, conectividad) y de widgets (login, offline, catálogo).
- [ ] T14 (Todos): Pruebas P01–P10 del reto con capturas y log en `docs/evidencias/mobile/`.
- [ ] T15 (Todos): README, `docs/arquitectura.md`, `docs/pruebas.md` y PDF con enlaces.
- [ ] T16 (Todos): Guion del video (5–8 min, participación de todo el equipo).

## Log

- L1: Task creada para el reto «Beyond the Browser» (móvil, offline-first, APK Android).
- L2: Ruta tecnológica elegida: Flutter (Ruta A), por aprendizaje del equipo; backend distribuido existente reutilizado.
- L3: Plan técnico completo redactado en `pdd/plan/beyond-the-browser-flutter.md`; pendiente de aprobación e implementación.
- L4: Plan aprobado como redacción. División en 5 paquetes funcionales (W1 núcleo/CI, W2 auth/sesión, W3 catálogo/lectura offline, W4 carrito/escritura offline/sync, W5 documentación) con dueños, dependencias, hitos y pruebas P01–P10 asignadas; lista para delegar entre 4 personas.
- L5: Briefs autónomos por paquete redactados en `docs/plan/mobile/` (índice + W1–W5), con contratos compartidos, archivos propios y Definition of Done. Subidos en el PR #49.
