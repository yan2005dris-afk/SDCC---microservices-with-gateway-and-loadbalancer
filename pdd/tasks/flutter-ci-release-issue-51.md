# Task: CI y Release Flutter (issue 51)

Slug: flutter-ci-release-issue-51
Status: active
Date: 2026-12-16

## Context

Automatizar análisis, pruebas y empaquetado de la app Flutter Beyond the Browser.
La issue GitHub #51 depende del scaffold Android de #50. El plan maestro móvil y
el brief W1 definen el workflow y la evidencia esperada.

## Specs

S1. Añadir `.github/workflows/flutter-mobile.yml` para compilar desde `src/mobile/` con Flutter estable.
S2. En PRs que afecten `src/mobile/**` o el workflow, ejecutar `flutter pub get`, `flutter analyze`, `flutter test` y `flutter build apk --debug`.
S3. Subir `app-debug.apk` como artefacto descargable en cada ejecución válida del pipeline.
S4. En tags `mobile-v*`, adjuntar la APK construida a un GitHub Release público.
S5. Incorporar evidencia P01 de una APK instalada en Android bajo `docs/evidencias/mobile/`; el artefacto por sí solo no prueba la instalación.
S6. Mantener permisos mínimos del workflow y no introducir secretos de aplicación.

## Tasks

- [ ] T1: Definir eventos, filtros de paths y permisos mínimos del workflow.
- [ ] T2: Configurar Flutter, dependencias, analyze, tests y build debug desde `src/mobile/`.
- [ ] T3: Publicar el artefacto APK en ejecuciones de PR/push.
- [ ] T4: En tags `mobile-v*`, publicar Release y adjuntar la APK generada.
- [ ] T5: Instalar la APK en emulador o dispositivo Android, capturar evidencia P01 y guardarla en `docs/evidencias/mobile/`.
- [ ] T6: Revisar ejecución del workflow de PR y, para Release, validar el flujo con un tag de prueba acordado antes de publicar una versión final.

## Log

- L1: Issue #51 revisada; está abierta y declara dependencia de #50.
- L2: Evidencia de instalación requiere emulador o dispositivo Android; un build CI exitoso solo demuestra que se produjo el APK.
