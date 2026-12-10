# W1 · Núcleo, infraestructura y CI

**Responsable propuesto:** Yandris
**Depende de:** nada (ruta crítica)
**Desbloquea a:** W2, W3, W4
**Rama sugerida:** `feat/mobile-w1-core`

## Objetivo

Dejar la base de la app Flutter lista y una APK instalable producida por CI, para
que las otras tres personas trabajen sobre contratos estables.

## Alcance

- Scaffold del proyecto Flutter en `src/mobile/` (`flutter create`).
- Estructura por capas: `app/`, `core/`, `data/`, `features/`, `shared/`.
- Tema Material 3, shell de navegación con bottom tabs (`go_router`) y pantallas
  placeholder de Catálogo, Pedidos y Perfil.
- `core/config`: `AppConfig` con `API_BASE_URL` por `--dart-define`.
- `core/network`: `dio` configurado con timeouts (conexión 5 s, recepción 30 s) e
  interceptor de token (lee de `TokenStore`) y de logging sin datos sensibles.
- `core/storage`: `TokenStore` con `flutter_secure_storage`.
- `core/connectivity`: `ConnectivityService` (`connectivity_plus` + probe a
  `GET {API}/actuator/health` con timeout de 2 s) y estado
  `online | offlineDevice | backendUnavailable`.
- `core/db`: `AppDatabase` con el esquema SQLite de la sección «Modelo local»
  del plan maestro (tablas vacías y migración v1).
- `core/error`: `AppException` y mapeo de errores HTTP.
- CI `.github/workflows/flutter-mobile.yml`: `flutter pub get`, `analyze`,
  `test`, `build apk --debug`, artefacto `app-debug.apk` y Release en tags
  `mobile-v*`.
- Evidencia P01 (APK instalada) y P04 (arranque offline) con capturas.

## Fuera de alcance

- Lógica de negocio de otras features (solo placeholders).
- `auth-service` (W2).
- DAOs específicos de catálogo/pedidos (W3).

## Archivos propios

```text
src/mobile/lib/main.dart
src/mobile/lib/app/**            # router, tema, shell
src/mobile/lib/core/**
src/mobile/test/core/**
.github/workflows/flutter-mobile.yml
```

## Definition of Done

- [ ] `flutter analyze` y `flutter test` en verde.
- [ ] El workflow de CI produce `app-debug.apk` descargable.
- [ ] La app arranca en Android y muestra las tabs.
- [ ] `AppDatabase` crea las tablas y expone un `Database` operativo.
- [ ] `ConnectivityService` distingue los tres estados con el backend arriba y abajo.
- [ ] Evidencias P01 y P04 en `docs/evidencias/mobile/`.
- [ ] Contratos de la carpeta `docs/plan/mobile/README.md` implementados sin cambios.

## Notas

- En esta máquina no hay Android SDK: instala el SDK de Flutter solo para
  `analyze`/`test` y deja la APK a CI.
- Si el proyecto `android/` se genera en CI, comitear el wrapper de Gradle
  generado por `flutter create` para que el build sea reproducible.
