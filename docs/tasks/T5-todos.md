# T5 — Documentación, pruebas y entrega

**Depende de:** T1–T4 completas  
**Fecha límite:** Día 7

---

## 1. Pruebas de supervivencia P01–P10

Ejecutar y grabar evidencia de cada prueba.

| Prueba | Procedimiento | Tarea relacionada |
|---|---|---|
| P01 | Instalar APK en Android real, verificar que ejecuta | T1 |
| P02 | Login + consultar catálogo y pedidos desde servidor | T2 |
| P03 | Modo avión → app reconoce pérdida de conectividad | T2 |
| P04 | Cerrar app sin conexión → volver a abrir → tabs cargan | T1 |
| P05 | Navegar catálogo y pedidos guardados sin internet | T3 |
| P06 | Intentar checkout sin red → queda como "pendiente" | T4 |
| P07 | Restablecer conexión → sync automático → datos actualizados | T4 |
| P08 | Cambiar stock en backend → refrescar app → se refleja | T3 |
| P09 | Parar backend (internet activo) → app muestra error remoto, local sigue | T4 |
| P10 | Levantar backend → app recupera comunicación sin reinstalar | T4 |

Cada evidencia: captura de pantalla o video corto en `docs/evidencias/mobile/P0X-*.png`.

---

## 2. README.md del proyecto

Archivo: `README.md` (raíz del repositorio) — sección "Beyond the Browser"  
O archivo separado: `src/mobile/README.md`

Contenido mínimo según el reto:

- [ ] Nombre y descripción de la aplicación
- [ ] Integrantes del equipo con sus tareas
- [ ] Tecnologías utilizadas y justificación (Flutter / Dart)
- [ ] Requisitos de instalación (Flutter SDK, Android SDK)
- [ ] Instrucciones de compilación y generación de la APK:
  ```bash
  cd src/mobile
  flutter pub get
  flutter build apk --release --dart-define=API_BASE_URL=http://<ip>:8080
  # output: build/app/outputs/flutter-apk/app-release.apk
  ```
- [ ] Configuración de los servicios remotos (`.env.example`)
- [ ] Diagrama de arquitectura (capas: Presentación → Lógica → Repositorio → Local/Remoto)
- [ ] Mecanismos de persistencia local (Drift + SQLite: tablas y esquema)
- [ ] Estrategia offline-first (caché primero, probe de conectividad, cola de pendientes)
- [ ] Manejo de errores y recuperación de conectividad
- [ ] Resultados de las pruebas P01–P10 (tabla con estado + link a evidencia)
- [ ] Limitaciones conocidas
- [ ] Enlace de descarga de la APK (GitHub Releases)
- [ ] Enlace al video de demostración

---

## 3. GitHub Release

- [ ] Tag `mobile-v1.0.0` → CI produce `app-release.apk` automáticamente
- [ ] Verificar que el artefacto es descargable sin sesión (ventana privada)
- [ ] Release notes con instrucciones de instalación mínimas

---

## 4. Diagrama de arquitectura

Archivo: `docs/architecture/mobile-architecture.md` o `.png`

- [ ] Diagrama de capas de la app Flutter
- [ ] Diagrama de integración con el backend (Gateway → servicios)
- [ ] Flujo de checkout offline → sync

---

## 5. Video de demostración (5–8 minutos)

Todos los integrantes deben aparecer. Guion sugerido:

| Segmento | Contenido | Duración aprox |
|---|---|---|
| Intro | Nombre del equipo, app y tecnología elegida | 30 s |
| Arquitectura | Diagrama + explicación de capas y backend | 60 s |
| Demo APK | Instalar APK en Android real, mostrar pantallas | 45 s |
| Online | Login, catálogo real, hacer un pedido (P02) | 60 s |
| Persistencia | Explicar SQLite: tablas, DAOs, flujo caché-primero | 45 s |
| Offline device | Modo avión → navegar catálogo guardado (P04, P05) | 45 s |
| Offline parcial | Backend caído, internet activo (P09) | 30 s |
| Sync | Reconectar → sync automático sin duplicados (P10) | 30 s |
| Conclusiones | Dificultades técnicas y aprendizajes | 30 s |

---

## 6. Documento PDF para aula virtual

Archivo: `GrupoXX_BeyondTheBrowser.pdf`

- [ ] Identificación de la asignatura
- [ ] Nombre del proyecto
- [ ] Nombres completos de los integrantes
- [ ] Tecnología seleccionada: Flutter / Dart
- [ ] Descripción breve de la solución
- [ ] Enlace al repositorio GitHub (público)
- [ ] Enlace de descarga de la APK (GitHub Releases)
- [ ] Enlace al video de demostración
- [ ] Verificar todos los enlaces en ventana privada antes de entregar

---

## Definition of Done

- [ ] Los 10 pruebas P01–P10 tienen evidencia en `docs/evidencias/mobile/`
- [ ] `README.md` cubre los 14 puntos del reto
- [ ] GitHub Release con APK descargable sin sesión
- [ ] Video de 5–8 minutos subido y enlace público
- [ ] PDF con todos los enlaces verificados entregado en el aula virtual
