# W5 · Documentación, PDF y video

**Responsable:** todo el equipo (coordina quien tenga menos carga de código esa semana)
**Depende de:** W1–W4

## Entregables

1. **README.md** con:
   - Nombre y descripción de la app.
   - Integrantes.
   - Tecnologías y justificación (Flutter, SQLite, dio, Riverpod).
   - Requisitos, instalación y cómo compilar/generar la APK.
   - Configuración de los servicios remotos (`API_BASE_URL`, auth).
   - Arquitectura y diagrama.
   - Persistencia local y estrategia offline.
   - Manejo de errores y recuperación de conectividad.
   - Resultados de las pruebas P01–P10.
   - Limitaciones y funcionalidades adicionales.
   - Enlaces a la APK (GitHub Releases) y al video.
2. **`docs/arquitectura.md`**: capas, diagrama, decisiones (SQLite como fuente local, cola idempotente, probe de backend) y estructura del repo.
3. **`docs/pruebas.md`**: tabla P01–P10 con procedimiento, resultado y captura.
4. **PDF de entrega** (`GrupoXX_BeyondTheBrowser.pdf`) con: asignatura, nombre del proyecto, integrantes, tecnología, descripción breve, repo, APK, video y ejecutables adicionales si hay.
5. **Video de 5–8 minutos** con la demo real:
   - Presentación y arquitectura.
   - APK instalada en Android.
   - Consumo remoto real.
   - Almacenamiento local explicado.
   - Modo avión, cierre y reapertura offline.
   - Consulta de datos guardados.
   - Reconexión y actualización.
   - Backend caído y recuperación.
   - Conclusiones y dificultades.

## Reparto sugerido de la redacción

| Persona | Sección |
|---|---|
| W1 | Arquitectura, instalación y compilación de la APK |
| W2 | Autenticación, sesión y configuración de servicios |
| W3 | Persistencia local y lectura offline |
| W4 | Escritura offline, sincronización y degradación controlada |
| Todos | Resultados P01–P10 y guion del video |

## Definition of Done

- [ ] README completo y enlazado desde la raíz del repo.
- [ ] `docs/arquitectura.md` y `docs/pruebas.md` terminados.
- [ ] APK publicada en GitHub Releases con enlace público.
- [ ] PDF de entrega generado con todos los enlaces verificados en ventana privada.
- [ ] Guion del video listo y grabación coordinada con todo el equipo.
