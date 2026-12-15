# T1 — Núcleo, infraestructura y CI

**Rama:** `feat/mobile-t1-core`  
**Depende de:** nada (ruta crítica — desbloquea T2, T3, T4)  
**RF:** RF01 (APK instalable), RF06 (inicio sin conexión), RF08 (estado de conectividad)  
**Pruebas:** P01 (instalar APK), P04 (cerrar y reabrir sin conexión)

---

## 1. Scaffold Flutter

- [ ] `flutter create --org com.distribuidos --project-name sdcc_mobile src/mobile/`
- [ ] Estructura de carpetas: `lib/app/`, `lib/core/`, `lib/data/`, `lib/features/`, `lib/shared/`
- [ ] Tema Material 3 en `app/theme.dart`
- [ ] `pubspec.yaml` con dependencias base:
  - `dio`, `go_router`, `flutter_riverpod`, `riverpod_annotation`
  - `drift` + `sqlite3_flutter_libs`, `path_provider`
  - `flutter_secure_storage`, `connectivity_plus`
  - `shared_preferences`, `intl`

## 2. Navegación (go_router)

- [ ] Shell con 4 tabs: Catálogo, Pedidos, Perfil, Carrito (badge)
- [ ] Rutas: `/login`, `/`, `/catalog`, `/catalog/:code`, `/orders`, `/orders/:id`, `/cart`, `/checkout`, `/profile`
- [ ] Pantallas placeholder en cada ruta (solo título + scaffold)
- [ ] Redirect a `/login` si no hay token

## 3. `core/config`

- [ ] `AppConfig.apiBaseUrl` via `--dart-define=API_BASE_URL=...`
- [ ] Default `http://10.0.2.2:8080` para emulador Android

## 4. `core/network`

- [ ] `dio` con `connectTimeout: 5s`, `receiveTimeout: 30s`
- [ ] Interceptor de token: lee de `TokenStore`, agrega `Authorization: Bearer`
- [ ] Interceptor de logging (sin exponer headers sensibles)
- [ ] `DioErrorMapper` → `AppException`

## 5. `core/storage`

- [ ] `TokenStore` (abstracta) + `SecureTokenStore` con `flutter_secure_storage`
- [ ] Test unitario con mock

## 6. `core/connectivity`

- [ ] `ConnectivityService` (abstracta) + implementación con `connectivity_plus`
- [ ] Probe a `GET {apiBaseUrl}/actuator/health` con timeout 2 s
- [ ] Tres estados: `online`, `offlineDevice`, `backendUnavailable`
- [ ] `ConnectivityBanner` widget reutilizable (amarillo = backend caído, rojo = sin red)
- [ ] Tests con backend mock

## 7. `core/db` — esquema SQLite (Drift)

```dart
// Tablas a definir:
class Products        // product_code PK, name, description, stock, unit_price, synced_at
class Orders          // order_number PK, status, total, created_at, synced_at
class OrderItems      // id PK, order_number FK, product_code, quantity, unit_price
class Sagas           // saga_id PK, order_number FK, status, updated_at
class PendingOps      // id PK, type, payload JSON, idempotency_key UNIQUE, attempts, last_error, created_at
class SyncMeta        // key PK, last_sync_at
```

- [ ] `AppDatabase` con migración v1
- [ ] Test que crea y abre la DB con `sqflite_common_ffi`

## 8. `core/error`

- [ ] `sealed class AppException` con subclases: `NetworkException`, `ServerException`, `UnauthorizedException`, `RejectedException`

## 9. CI — GitHub Actions

Archivo: `.github/workflows/flutter-mobile.yml`

- [ ] Trigger: push a ramas `feat/mobile-*` y `feat/beyond-the-browser-flutter`
- [ ] Steps:
  ```yaml
  - flutter pub get
  - flutter analyze
  - flutter test
  - flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:8080
  ```
- [ ] Artefacto: `app-debug.apk` (retention 7 días)
- [ ] Release automático en tags `mobile-v*` → sube la APK a GitHub Releases

## 10. Evidencias

- [ ] **P01**: captura de la APK instalada y ejecutándose en Android
- [ ] **P04**: captura de la app abriendo en modo avión (tabs cargan, sin crash)
- [ ] Guardar en `docs/evidencias/mobile/P01-*.png` y `P04-*.png`

---

## Definition of Done

- [ ] `flutter analyze` sin errores ni warnings
- [ ] `flutter test` en verde
- [ ] CI produce `app-debug.apk` descargable
- [ ] App arranca en Android y muestra las tabs
- [ ] `ConnectivityService` distingue los 3 estados
- [ ] `AppDatabase` crea todas las tablas sin error
- [ ] Contratos del `README.md` del equipo implementados sin modificar firmas
- [ ] No hay credenciales ni secretos en el código

## Archivos propios

```
src/mobile/lib/main.dart
src/mobile/lib/app/**
src/mobile/lib/core/**
src/mobile/test/core/**
src/mobile/pubspec.yaml
.github/workflows/flutter-mobile.yml
```
