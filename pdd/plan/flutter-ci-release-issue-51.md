# Plan PDD: CI y Release Flutter (issue 51)

Status: plan

## 1. Descripción y alcance

Crear un workflow dedicado a Flutter que valide y construya la APK debug,
publique el binario como artefacto de Actions en cada ejecución y adjunte ese
binario a un GitHub Release al recibir un tag `mobile-v*`.

La entrega incluye evidencia P01 de instalación real en Android. Esa evidencia
requiere un emulador o dispositivo y no se sustituye por el éxito del build.
No se publicará un Release en cada PR.

Tamaño estimado: S. Entrega: PR a `feat/beyond-the-browser-flutter` después de
integrar #50.

## 2. Dependencias previas

- **Bloqueante:** issue #50 integrada: `src/mobile/`, `pubspec.yaml`, tests y wrapper Gradle disponibles.
- Debe existir un emulador o dispositivo Android accesible para capturar P01.
- Permisos del repositorio para crear Releases desde GitHub Actions.

## 3. Specs numeradas

- **S1**: Workflow `.github/workflows/flutter-mobile.yml` con Flutter estable y working directory `src/mobile/`.
- **S2**: Para PRs y pushes relevantes, correr `flutter pub get`, `flutter analyze`, `flutter test` y `flutter build apk --debug`.
- **S3**: Usar filtros de paths para el código móvil y el propio workflow; procesar tags `mobile-v*` independientemente de esos filtros.
- **S4**: Subir `build/app/outputs/flutter-apk/app-debug.apk` mediante Actions artifact en cada pipeline exitoso.
- **S5**: En tag `mobile-v*`, generar Release público y adjuntar la misma APK construida.
- **S6**: Aplicar permisos mínimos (`contents: write` solo al job que publica Release); evitar secretos de app y no imprimir credenciales.
- **S7**: Evidencia P01 guardada en `docs/evidencias/mobile/`, identificando el tag/commit y mostrando la app instalada y abierta.

## 4. Contrato de entrada

- App Android construible y testeable proporcionada por #50.
- Rama de integración `feat/beyond-the-browser-flutter` y política de ramas del repositorio.
- Convención de tags `mobile-v*`.
- Token `GITHUB_TOKEN` provisto por Actions con permisos de contenido solo para Release; no se requiere PAT.

## 5. Contrato de salida

- `.github/workflows/flutter-mobile.yml` ejecuta análisis, pruebas y build en PRs que toquen `src/mobile/**` o el workflow.
- Cada ejecución válida publica el APK en la sección Artifacts con nombre identificable, por ejemplo `sdcc-mobile-apk`.
- Un tag `mobile-v*` ejecuta el mismo build y crea un Release público que contiene `app-debug.apk`.
- P01 está versionada bajo `docs/evidencias/mobile/` y corresponde a la APK obtenida del pipeline.
- Evidencia de validación: enlace/ID de una ejecución de PR correcta y URL del Release de prueba o Release final.

## 6. Seguridad y resiliencia

- Declarar permisos de workflow de mínimo privilegio; limitar escritura de contenidos al job de Release.
- No usar secretos adicionales si `GITHUB_TOKEN` basta; no habilitar `write-all`.
- Fijar acciones a versiones estables ya adoptadas por el repositorio y mantener los pasos de Release condicionados estrictamente a refs `refs/tags/mobile-v*`.
- Si analyze, tests o build fallan, no subir ni publicar APK incompleta. El Release solo se crea después de los gates verdes.
- El build debug sirve para instalación/evaluación; no representa una distribución firmada de producción.
- Riesgo de verificación: un tag real publica un Release público; validar primero en un tag de prueba acordado que también cumpla `mobile-v*` o revisar cuidadosamente el evento antes del merge.

## 7. Archivos afectados

- `.github/workflows/flutter-mobile.yml`
- `docs/evidencias/mobile/**` (captura y metadatos mínimos de P01)
