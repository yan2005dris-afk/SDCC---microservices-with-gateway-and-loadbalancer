# Task: Flutter scaffold y navegación (issue 50)

Slug: flutter-scaffold-issue-50
Status: active
Date: 2026-12-16

## Context

Implementar la primera entrega de la app móvil Beyond the Browser en `src/mobile/`.
El plan maestro está en `pdd/plan/beyond-the-browser-flutter.md` y el brief W1 en
`docs/plan/mobile/W1-nucleo-e-infraestructura.md`. La issue GitHub #50 limita esta
tarea al scaffold, navegación y tema; los servicios funcionales de red,
conectividad, almacenamiento y SQLite del W1 maestro quedan como trabajo posterior
del núcleo, sin bloquear el shell de navegación.

## Specs

S1. Crear el proyecto Flutter estable para Android en `src/mobile/`.
S2. Establecer carpetas `app/`, `core/`, `data/`, `features/` y `shared/` bajo `lib/`.
S3. Configurar Material 3 y `go_router` con shell persistente de tres tabs: Catálogo, Pedidos y Perfil.
S4. Implementar rutas `/login`, `/catalog`, `/orders`, `/profile`, `/catalog/:productCode`, `/cart`, `/checkout` y `/orders/:orderNumber`, con placeholders donde corresponda.
S5. Incluir wrapper Gradle y archivos Android generados para que el proyecto sea reproducible desde CI.
S6. La app inicia en Android mostrando las tres tabs; `flutter analyze` y `flutter test` terminan correctamente.

## Tasks

- [ ] T1: Generar el proyecto Flutter en `src/mobile/` y verificar la estructura Android y Gradle.
- [ ] T2: Configurar dependencias, Material 3, router y shell de navegación.
- [ ] T3: Implementar placeholders de Catálogo, Pedidos, Perfil, Login, detalle, carrito y checkout.
- [ ] T4: Añadir pruebas de widget/router para las tres tabs y rutas solicitadas.
- [ ] T5: Validar inicio Android, `flutter analyze` y `flutter test`; registrar resultados en el PR.

## Log

- L1: Issue #50 revisada; está abierta y es prerrequisito de #51.
- L2: Plan separado del CI (#51). El alcance funcional adicional de W1 (cliente HTTP, token, conectividad y SQLite) no se presupone terminado con este scaffold.
