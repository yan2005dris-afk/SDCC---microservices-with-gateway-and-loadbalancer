# Evidencia PDD: CI y Release de Flutter (issue 51)

Status: progress

## Origen de la tarea y alcance

- Tarea SQLite: `flutter-ci-release-issue-51` (`task-flutter-ci-release-issue-51`), estado `progress`.
- Alcance aprobado: añadir `.github/workflows/flutter-mobile.yml` para validar Flutter, subir el artefacto APK y publicar un Release ante tags; no crear ni publicar un tag/Release durante esta tarea.
- El worktree actual no contiene `src/mobile/`; la rama objetivo `feat/beyond-the-browser-flutter` sí contiene el scaffold de #50 y es la base de integración prevista.
- No se modificaron `src/frontend/` ni la lógica offline de la aplicación.

## Evidencia de implementación

- El workflow prepara Flutter estable y ejecuta `flutter pub get`, `flutter analyze`, `flutter test` y `flutter build apk --debug` con `src/mobile/` como directorio de trabajo.
- La validación sube `src/mobile/build/app/outputs/flutter-apk/app-debug.apk` como artefacto `sdcc-mobile-apk`.
- El job independiente `release` está condicionado a `refs/tags/mobile-v*`, descarga el artefacto y ejecuta `gh release create`; solo este job solicita `contents: write`.
- Según la documentación de GitHub, los filtros `paths` no se evalúan para pushes de tags, por lo que un tag coincidente `mobile-v*` no queda bloqueado por los filtros de archivos. Fuente: <https://docs.github.com/actions/using-workflows/workflow-syntax-for-github-actions>.

## Informe de verificación

Cada fila representa un check. El estado es exactamente uno de `passed`, `failed`, `not_run` o `inconclusive`. No hay enlace de salida de Actions porque no se hizo push ni se creó una ejecución.

| Specs | Requerido | Comando exacto o job CI | Estado | Código de salida / resultado | Salida observada | Enlace de salida |
|---|---|---|---|---|---|---|
| S1, S3, S4, S5, S6 | yes | `python3 -c 'from pathlib import Path; s=Path(".github/workflows/flutter-mobile.yml").read_text(); required=("pull_request:","src/mobile/**",".github/workflows/flutter-mobile.yml","branches:","mobile-v*","uses: actions/checkout@v4","channel: stable","working-directory: src/mobile","run: flutter pub get","run: flutter analyze","run: flutter test","run: flutter build apk --debug","actions/upload-artifact@v4","name: sdcc-mobile-apk","src/mobile/build/app/outputs/flutter-apk/app-debug.apk","if: startsWith(github.ref,","refs/tags/mobile-v","needs: validate","actions/download-artifact@v4","gh release create","release-assets/app-debug.apk","permissions: {}","contents: read","contents: write","name: Create public GitHub Release","GH_TOKEN: ${{ github.token }}"); missing=[x for x in required if x not in s]; assert not missing and s.count("contents: write")==1 and "contents: write" in s.split("  release:",1)[1] and "write-all" not in s and "secrets." not in s; print(f"PASS: {len(required)} workflow contract tokens present; write permission scoped to release; no extra secrets")'` | passed | 0 | `PASS: 26 workflow contract tokens present; write permission scoped to release; no extra secrets` | N/A (salida local) |
| S1–S6 | no | `git diff --check` | passed | 0 | No se reportaron errores de espacios en blanco. | N/A (salida local) |
| S1–S6 | no | `if command -v actionlint >/dev/null 2>&1; then actionlint .github/workflows/flutter-mobile.yml; else printf 'actionlint unavailable\n'; exit 127; fi` | not_run | 127 | `actionlint unavailable` | N/A |
| S1 | no | `ruby -e 'require "yaml"; YAML.parse_file(".github/workflows/flutter-mobile.yml"); puts "YAML syntax OK"'` | not_run | 127 | `ruby: command not found` | N/A |
| S1 | no | `python3 -c 'import yaml; yaml.safe_load(open(".github/workflows/flutter-mobile.yml"))'` | not_run | Parser no disponible | `PyYAML unavailable` (el sondeo de disponibilidad terminó en 0); no se analizó el YAML. | N/A |
| S2 | yes | `cd src/mobile && flutter pub get` | not_run | No ejecutado | `flutter --version` terminó en 127 (`flutter: command not found`); `src/mobile/` no existe en este worktree. | N/A |
| S2 | yes | `cd src/mobile && flutter analyze` | not_run | No ejecutado | SDK Flutter no disponible y `src/mobile/` no existe en este worktree. | N/A |
| S2 | yes | `cd src/mobile && flutter test` | not_run | No ejecutado | SDK Flutter no disponible y `src/mobile/` no existe en este worktree. | N/A |
| S2 | yes | `cd src/mobile && flutter build apk --debug` | not_run | No ejecutado | SDK Flutter no disponible y `src/mobile/` no existe en este worktree. | N/A |
| S2, S3, S4 | yes | Job de Actions `Flutter Mobile CI / validate` | not_run | Sin ejecución | No se inició un PR/push desde este worktree; el upload del artefacto y los triggers reales siguen sin verificarse en CI. | N/A |
| S5 | yes | Job de Actions `Flutter Mobile CI / release` para `refs/tags/mobile-v*` | not_run | Omitido intencionalmente | No se creó tag ni Release, según lo requerido. La publicación del Release sigue sin verificarse. | N/A |
| S7 | yes | P01: instalación y apertura Android; detección del dispositivo con `adb devices -l` | not_run | `adb devices -l` terminó en 127; `command -v emulator` terminó en 1 | `adb: command not found`; no hay ejecutable `emulator` ni variables de entorno Android. No se intentó P01 ni se fabricó captura/log. | N/A |

## Bloqueos y evidencia requerida pendiente

- S2: los comandos Flutter y la ejecución CI siguen pendientes; este worktree carece de la app y del SDK Flutter, y CI no se ha disparado. La rama objetivo de integración contiene el scaffold de #50.
- S5: la publicación del Release queda sin verificar deliberadamente, ya que ahora no se puede crear ningún tag ni Release.
- S7: P01 está bloqueada porque no hay herramientas ADB/dispositivo/emulador accesibles; capturar evidencia real de instalación y apertura cuando haya un dispositivo disponible.

## Resultado de revisión automática y límites

- Auto-review de Pandorx en `job-1797398688526034471` encontró bloqueantes de
  evidencia, no defectos confirmados de sintaxis o lógica: S2–S4 no tienen una
  ejecución del workflow/Actions; S5 no tiene ejecución con tag `mobile-v*`;
  S7 no tiene instalación P01. Estos checks siguen abiertos hasta correrlos en
  la rama integrada y con un dispositivo disponible.
- La rama aislada `feat/flutter-ci-release-issue-51` se creó desde una revisión
  anterior a #50 y no tenía `src/mobile/`; la rama actual de integración sí lo
  contiene (`7cba1da`). Por eso la validación local del job de CI no se podía
  ejecutar en el worktree de #51; falta ejecutar CI tras publicar la rama
  integrada.
- El rol reviewer independiente de Pandorx fue rechazado al invocarlo desde
  el orquestador: `the role "reviewer" cannot review its own work`. Tampoco
  terminó por separado la revisión independiente del worker. Solo se dispone
  del auto-review de contrato y de la inspección manual del orquestador.
- Hallazgos menores de hardening del auto-review: las actions usan tags
  mutables (`@v4`, `@v2`) en vez de SHA completos y los jobs no declaran
  `timeout-minutes`. No bloquean el alcance funcional acordado, pero pueden
  endurecerse antes de publicar una Release.
