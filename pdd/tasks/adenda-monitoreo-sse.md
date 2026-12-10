# Task: Adenda técnica — panel de monitoreo, comunicación reactiva y P11–P15

Slug: adenda-monitoreo-sse
Status: active
Date: 2026-12-09

## Context

La ADENDA TÉCNICA del reto exige que el sistema distribuido sea además una
aplicación funcional, observable y tolerante a fallos: portal de usuario y
panel de monitoreo con datos reales, actualización reactiva por SSE o
WebSocket, concurrencia sobre recursos limitados, escenarios de caída y las
pruebas P11–P15. El portal de usuario y el despliegue del frontend ya están
cubiertos por el PDD `frontend-tienda-react`; este ítem cierra lo que falta:
panel de monitoreo, SSE, P12–P15 y la documentación de entrega.

## Specs

S1. Persistencia de transiciones de Saga y agregados de procesos consultables.
S2. Snapshot de monitoreo con disponibilidad real de servicios Java, Python, Go y RabbitMQ, procesos por estado y colas (pendientes/DLQ).
S3. Historial por `correlationId`: transiciones, eventos Outbox/Inbox y reintentos.
S4. Stream SSE global y por pedido, con replay por `Last-Event-ID`, heartbeat y cierre en estado terminal.
S5. SSE expuesto de forma segura por gateway y nginx (sin cortar la conexión larga), sin que el navegador hable con RabbitMQ ni con servicios internos.
S6. Panel `/monitoreo` en el frontend con disponibilidad, procesos, colas, feed en vivo y búsqueda por correlación.
S7. Detalle de pedido con SSE en lugar de polling, indicador de conexión y re-sincronización del estado persistido.
S8. P13: tres solicitudes concurrentes sobre stock limitado sin sobreventa ni duplicados.
S9. P15: caída de servicio con operaciones en curso, impacto y recuperación/compensación observados desde ambas interfaces; evidencias P11, P12 y P14.
S10. Documentación de entrega actualizada: README con tabla P01–P15, diagrama de arquitectura, informe PDF y guion del video.

## Tasks

- [ ] T1: Tabla `order_saga_transitions`, entidad, repositorio y escritura transaccional en `SagaPersistenceService`.
- [ ] T2: Endpoints REST de monitoreo (snapshot y correlación) y clientes de disponibilidad con timeouts.
- [ ] T3: Servicio SSE con fanout respaldado por la tabla persistida, replay y heartbeat.
- [ ] T4: Ruta SSE dedicada en el gateway y ajustes de buffering/timeout en nginx.
- [ ] T5: Endpoint HTTP de salud en fulfillment-service (Go).
- [ ] T6: Tipos, cliente API y hooks de stream en el frontend.
- [ ] T7: Página `/monitoreo` y enlace de navegación.
- [ ] T8: Detalle de pedido reactivo con SSE y re-sincronización.
- [ ] T9: Scripts reproducibles y evidencias P11–P15 (logs + capturas).
- [ ] T10: README, diagrama de arquitectura, tabla de evidencias y guion del video.
- [ ] T11: Informe PDF actualizado a P01–P15 si el toolchain LaTeX está disponible.
- [ ] T12: Verificación final: builds, tests, flujo e2e y P11–P15 con el stack real.

## Log

- L1: Task creada a partir de la ADENDA TÉCNICA del reto y del diagnóstico de cumplimiento parcial.
- L2: Specs S1..S10 y tareas T1..T12 definidas; se mantiene el portal de usuario como ya cumplido.
- L3: Plan técnico redactado en `pdd/plan/adenda-monitoreo-sse.md`; pendiente de aprobación del humano.
- L4: Aprobado e implementado: tabla de transiciones, endpoints de monitoreo y correlación, SSE global y por pedido con replay, panel `/monitoreo`, detalle reactivo, health HTTP del servicio Go y evidencias P11–P15. Evidencia S1..S10 en `pdd/review/adenda-monitoreo-sse.md`.
