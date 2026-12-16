# Plan PDD: Flutter scaffold y navegación (issue 50)

Status: progress

## 1. Descripción y alcance

Crear el scaffold mínimo funcional de la app Flutter en `src/mobile/`, con capas,
Material 3, navegación declarativa y placeholders para las pantallas acordadas.
El shell deja contratos de rutas estables para W2–W4. Incluye el wrapper Gradle
para builds reproducibles.

La issue #50 cubre el scaffold y las rutas. El plan W1 maestro también enumera
cliente HTTP, token seguro, conectividad y SQLite; esos componentes no se
consideran satisfechos por añadir carpetas vacías y deben quedar como tarea
separada del núcleo antes de que las features los consuman.

Tamaño estimado: M. Entrega: PR a `feat/beyond-the-browser-flutter`.

## 2. Dependencias previas

- Plan maestro `beyond-the-browser-flutter` y contratos/rutas de `docs/plan/mobile/README.md`.
- Ninguna otra issue de implementación. La issue #51 depende de que este scaffold se integre.
- Flutter estable y Android SDK disponibles en el entorno de validación (CI o equipo Android).

## 3. Specs numeradas

- **S1**: Proyecto Flutter estable y módulo Android bajo `src/mobile/`.
- **S2**: Estructura `lib/app`, `lib/core`, `lib/data`, `lib/features` y `lib/shared`.
- **S3**: Tema Material 3 y `go_router` con shell de tabs persistente para Catálogo, Pedidos y Perfil.
- **S4**: Rutas `/login`, `/catalog`, `/orders`, `/profile`, `/catalog/:productCode`, `/cart`, `/checkout` y `/orders/:orderNumber`.
- **S5**: Pantallas placeholder navegables; las rutas de catálogo, pedidos y perfil aparecen en las tabs.
- **S6**: Wrapper Gradle y configuración Android generada y versionada.
- **S7**: La app arranca en Android y pasan `flutter analyze` y `flutter test`.

## 4. Contrato de entrada

- Convenciones de rutas en `docs/plan/mobile/README.md`.
- Directorio `src/mobile/` libre para el nuevo proyecto; no se modifica `src/frontend/`.
- API base y contratos Dart definidos por el plan maestro; esta entrega solo establece el shell y no consume la API.

## 5. Contrato de salida

- Proyecto con `pubspec.yaml`, `lib/main.dart`, estructura por capas, tema, router, pantallas placeholder, `test/` y proyecto `android/` con wrapper Gradle.
- Shell visible en Android con tabs Catálogo, Pedidos y Perfil.
- Todas las rutas declaradas y cubiertas por pruebas de navegación; las rutas sin tab abren una pantalla placeholder sin perder el shell cuando corresponda.
- Comandos de validación registrados: `flutter pub get`, `flutter analyze`, `flutter test` y build/arranque Android. Resultados verdes requeridos antes del merge.
- No se afirma que el núcleo offline-first (SQLite, conectividad, token o cliente API) esté implementado.

## 6. Seguridad y resiliencia

- No incluir secretos ni endpoints de producción; las pantallas no envían solicitudes de red.
- Mantener configuración Android mínima generada por Flutter y el wrapper necesario para reproducir el build.
- Conservar estados de navegación al cambiar entre tabs y manejar rutas desconocidas con una pantalla de error controlada.
- Riesgo de entorno: la generación o validación Android puede requerir SDK; el plan maestro indica que esta máquina quizá no lo tenga. CI puede validar el build, pero la prueba visual de arranque requiere emulador o dispositivo.

## 7. Archivos afectados

- `src/mobile/pubspec.yaml`, `src/mobile/pubspec.lock`
- `src/mobile/lib/main.dart`, `src/mobile/lib/app/**`, `src/mobile/lib/features/**`, estructura base `core/`, `data/`, `shared/`
- `src/mobile/test/**`
- `src/mobile/android/**` incluyendo Gradle wrapper

## 8. Evidencia de implementación y verificación

La primera ejecución Pandorx (`job-1797396430756857755`) instaló Flutter 3.50.3
en un directorio temporal y ejecutó `pub get`, `analyze` y `test`; el estado
registrado por Pandorx informó resolución correcta, análisis sin hallazgos y
cuatro widget tests aprobados. La reanudación (`job-1797397689234644116`) no
tenía Flutter en `PATH`; sus fallos de comando no invalidan los resultados
previos, pero tampoco se usan como evidencia de un gate verde. No hay enlaces
a logs externos disponibles. Android sigue sin Java, SDK y `adb`.

| Specs | Requerido | Check (comando exacto) | Estado | Código / resultado observado | Enlace de salida |
|---|---|---|---|---|---|
| S1, S7 | Sí | `PUB_CACHE="$JUNIE_TMPDIR/pub-cache" FLUTTER_SUPPRESS_ANALYTICS=true "$JUNIE_TMPDIR/flutter/bin/flutter" pub get` | passed | 0; Flutter 3.50.3 descargado y verificado por SHA-256; resolución de dependencias correcta. | Estado Pandorx `job-1797396430756857755`; sin log externo. |
| S7 | Sí | `PUB_CACHE="$JUNIE_TMPDIR/pub-cache" FLUTTER_SUPPRESS_ANALYTICS=true "$JUNIE_TMPDIR/flutter/bin/flutter" analyze` | passed | 0; `Flutter analysis completed successfully with no issues found.` | Estado Pandorx `job-1797396430756857755`; sin log externo. |
| S3, S4, S5, S7 | Sí | `PUB_CACHE="$JUNIE_TMPDIR/pub-cache" FLUTTER_SUPPRESS_ANALYTICS=true "$JUNIE_TMPDIR/flutter/bin/flutter" test` | passed | 0; `The Flutter test suite completed successfully; all four widget tests passed.` | Estado Pandorx `job-1797396430756857755`; sin log externo. |
| S7 | Sí | `cd src/mobile && flutter run` | not_run | 127; `flutter: command not found` (la aplicación no inició). | No hay log externo; salida registrada aquí. |
| S7 | No (diagnóstico) | `"$JUNIE_TMPDIR/flutter/bin/flutter" doctor -v` | passed | 0; Flutter Doctor terminó y reportó problemas en cuatro categorías, entre ellos Flutter/Dart fuera de `PATH`; no había `adb`, Java ni SDK Android configurado. | Estado Pandorx `job-1797396430756857755`; sin log externo. |
| S6, S7 | Sí | `src/mobile/android/gradlew --version` | inconclusive | 1; terminó antes de Gradle: `ERROR: JAVA_HOME is not set and no 'java' command could be found in your PATH.` | No hay log externo; salida registrada aquí. |
| S6, S7 | Sí | `cd src/mobile/android && ./gradlew assembleDebug` | inconclusive | 1; terminó antes de ejecutar Gradle por falta de `JAVA_HOME`/`java`, con el mismo mensaje anterior. | No hay log externo; salida registrada aquí. |
| S7 | Sí (arranque Android) | `command -v adb` | failed | 1; salida vacía; `adb` no está disponible en `PATH`. | No hay log externo; salida registrada aquí. |
| S7 | No (diagnóstico) | `printenv ANDROID_HOME ANDROID_SDK_ROOT` | inconclusive | 1; salida vacía; no hay rutas SDK expuestas por esas variables. Esto no demuestra si existe un SDK en otra ubicación. | No hay log externo; salida registrada aquí. |
| S6 | No (preflight) | `gradle --version` | not_run | 127; `gradle: command not found`. | No hay log externo; salida registrada aquí. |
| S2 | Sí | `test -d src/mobile/lib/data` | passed | 0; el directorio existe en el worktree. | No hay log externo; salida registrada aquí. |
| S2 | Sí | `test -f src/mobile/lib/data/.gitkeep` | passed | 0; marcador presente para conservar la capa vacía en Git. | No hay log externo; salida registrada aquí. |
| S6 | No (preflight) | `test -f src/mobile/android/gradle/wrapper/gradle-wrapper.jar` | passed | 0; el JAR del wrapper existe. | No hay log externo; salida registrada aquí. |
| S6 | No (preflight) | `unzip -t src/mobile/android/gradle/wrapper/gradle-wrapper.jar` | passed | 0; `No errors detected in compressed data`. | No hay log externo; salida registrada aquí. |
| S6 | No (preflight) | `stat -c '%A %a %n' src/mobile/android/gradlew src/mobile/android/gradlew.bat src/mobile/android/gradle/wrapper/gradle-wrapper.properties` | passed | 0; `gradlew` es `-rwxr-xr-x` (755); los otros dos archivos son 644. | No hay log externo; salida registrada aquí. |
| S2, S6 | Sí (diagnóstico inicial) | `git check-ignore -v src/mobile/android/gradle/wrapper/gradle-wrapper.jar src/mobile/lib/data/.gitkeep` | failed | 0; antes de la corrección: `.gitignore:12:*.jar` y `.gitignore:65:data/` los excluían. Se añadieron excepciones específicas en `src/mobile/.gitignore`. | No hay log externo; salida registrada aquí. |
| S2, S6 | Sí | `git ls-files --error-unmatch src/mobile/android/gradle/wrapper/gradle-wrapper.jar src/mobile/lib/data/.gitkeep` | passed | 0; ambos paths aparecen en el índice. | No hay log externo; salida registrada aquí. |
| S1–S7 (artefacto PDD) | Sí | `pandorx pdd doctor` | passed | 0; `No stale items found.` | No hay log externo; salida registrada aquí. |
| S1–S7 (higiene del diff) | Sí | `git diff --check` | passed | 0; sin salida (no se detectó whitespace problemático). | No hay log externo; salida registrada aquí. |
| S1–S7 (higiene del diff staged) | Sí | `git diff --cached --check` | passed | 0; sin salida (no se detectó whitespace problemático). | No hay log externo; salida registrada aquí. |
| S1–S7 (revisión independiente) | Sí | `pandorx delegate --role reviewer --host codex ... --workspace '<worktree #50>' --live` | blocked | Pandorx rechazó la ejecución con `the role "reviewer" cannot review its own work`; no se obtuvo revisión independiente. El auto-review señaló evidencia Android inconclusa en S6/S7. | Estado Pandorx `job-1797397689234644116`; sin log externo. |

No se encontró un workflow Flutter/Android en `.github/workflows`; no hay un
job de CI ni enlace a sus logs para sustituir los gates Android inconclusos.
El JAR y los permisos del wrapper se verificaron, pero su versión/build siguen
sin validación funcional por falta de Java. La ausencia de `adb` en `PATH` fue
observada; Flutter Doctor no pudo confirmar si hay un SDK en otra ubicación.
El JAR y el marcador `lib/data/.gitkeep` estaban inicialmente excluidos por
reglas globales; las excepciones locales los dejaron en el índice. El build y
arranque Android requeridos permanecen sin evidencia satisfactoria. La revisión
independiente también está pendiente para el orquestador padre; este worker no
puede iniciar el rol reviewer ni otro agente.
