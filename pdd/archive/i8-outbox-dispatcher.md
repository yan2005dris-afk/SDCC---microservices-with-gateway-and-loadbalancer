# Plan PDD: [I8] Despachar Outbox con publisher confirms y recuperación (#27)

Status: done

## Resumen
Implementar el despachador Outbox (`OutboxDispatcher`) en `src/order-service` con Spring AMQP, *publisher confirms*, mensajes persistentes, manejo explícito de errores/reintentos y recuperación automática al volver RabbitMQ.

## Pasos de Implementación
1. **Dependencias y configuración (`S1`)**:
   - Añadir `spring-boot-starter-amqp` a `src/order-service/pom.xml`.
   - Configurar `spring.rabbitmq.*` (`publisher-confirm-type: correlated`, `publisher-returns: true`) y `sdcc.outbox.*` en `application.yml` y variables de entorno RabbitMQ en `compose.yaml` para `order-service`.
2. **Publicador AMQP con Publisher Confirms (`S2`)**:
   - Crear paquete `com.distribuidos.order.outbox` con `OutboxProperties`, `OutboxPublisher` (interfaz) y `RabbitOutboxPublisher` que serializa el envelope estándar, publica con `PERSISTENT` + `mandatory` y espera confirmación síncrona con timeout.
3. **Dispatcher y persistencia (`S3`)**:
   - Extender `OutboxEventRepository` si es necesario (lote ordenado por `createdAt` con `Pageable` / `FOR UPDATE SKIP LOCKED` o consulta en `PRIMARY`).
   - Implementar `OutboxDispatcher` (`@Scheduled`) que marca `PUBLISHED` solo tras confirmación, incrementa `retry_count` ante fallo y reintenta automáticamente al volver el broker.
4. **Documentación (`S4`)**:
   - Documentar la ventana *publicar → confirmar → caída antes de marcar* y la deduplicación por `eventId` en `docs/architecture/RABBITMQ_TOPOLOGY.md`.
5. **Pruebas y verificación (`S5`)**:
   - Escribir tests unitarios para `RabbitOutboxPublisher` y `OutboxDispatcher` (ACK, NACK, broker caído, recuperación automática, mismo `eventId`).
   - Ejecutar `mvn test` en `src/order-service`.

## 8. Evidencia y Verificación

Cada entrada registra las especificaciones cubiertas, si es requerida, el comando ejecutado, su resultado observado y la salida disponible. Los comandos Maven se ejecutaron en una imagen Maven 3.9.9/JDK 21, con el proyecto copiado al contenedor.

| Check | Specs | Requerida | Comando / job exacto | Estado | Código / resultado observado | Salida |
|---|---|---|---|---|---|---|
| Compose válido | S1 | Sí | `docker compose -f ../../compose.yaml config --quiet` (cwd: `src/order-service`) | passed | Exit 0; sin salida de error. | No hay archivo de salida disponible. |
| Tests focalizados, primer intento | S2, S3, S5 | Sí | `docker build --progress=plain --tag junie-order-service-tests:local --file - /home/yan2005dris-afk/Documentos/GitHub/SDCC---microservices-with-gateway-and-loadbalancer/src`; Dockerfile por stdin: Maven 3.9.9/JDK 21, `WORKDIR /workspace/order-service`, `RUN mvn -Dtest=RabbitOutboxPublisherTest,OutboxDispatcherTest test`. | failed | Exit 1; 9 tests, 8 pasaron y falló la aserción del texto del timeout por diferencia de mayúscula inicial (`Timed out`/`timed out`). Se corrigió el diagnóstico y se repitió el check. | [Salida del primer intento](file:///home/yan2005dris-afk/.junie/sessions/session-261208-013201-1jcv/task-261208-013201-1i96/terminal-output/terminal-output-4098091126791317872.txt) |
| Tests focalizados corregidos | S2, S3, S5 | Sí | `docker build --progress=plain --tag junie-order-service-tests:local --file - /home/yan2005dris-afk/Documentos/GitHub/SDCC---microservices-with-gateway-and-loadbalancer/src`; Dockerfile por stdin: Maven 3.9.9/JDK 21, `WORKDIR /workspace/order-service`, `RUN mvn -Dtest=RabbitOutboxPublisherTest,OutboxDispatcherTest test`. | passed | Exit 0; 9 tests, 0 fallos, 0 errores, 0 omitidos. | [Salida de tests focalizados](file:///home/yan2005dris-afk/.junie/sessions/session-261208-013201-1jcv/task-261208-013201-1i96/terminal-output/terminal-output-2514073902243945641.txt) |
| Formato inicial | S2, S3 | No | `docker build --progress=plain --tag junie-order-service-spotless:local --file - /home/yan2005dris-afk/Documentos/GitHub/SDCC---microservices-with-gateway-and-loadbalancer/src`; Dockerfile por stdin en `order-service`: `RUN mvn spotless:check`. | failed | Exit 1; Spotless detectó formato en siete fuentes/tests nuevos. Se aplicó `mvn spotless:apply` y se volvió a verificar. | [Salida del check inicial](file:///home/yan2005dris-afk/.junie/sessions/session-261208-013201-1jcv/task-261208-013201-1i96/terminal-output/terminal-output-18445841984077615238.txt) |
| Spotless final | S2, S3 | No | `docker build --progress=plain --tag junie-order-service-verified:local --file - /home/yan2005dris-afk/Documentos/GitHub/SDCC---microservices-with-gateway-and-loadbalancer/src`; Dockerfile por stdin en `order-service`: `RUN mvn spotless:check && mvn test`. | passed | Exit 0; Spotless verificó 104 archivos y el build terminó correctamente. | [Salida final Spotless y Maven](file:///home/yan2005dris-afk/.junie/sessions/session-261208-013201-1jcv/task-261208-013201-1i96/terminal-output/terminal-output-9429056306428226655.txt) |
| Suite completa | S2, S3, S5 | Sí | `mvn test` (Dockerfile `RUN mvn spotless:check && mvn test`; `WORKDIR /workspace/order-service`, imagen Maven 3.9.9/JDK 21). | passed | Exit 0; 106 tests, 0 fallos, 0 errores, 0 omitidos; `BUILD SUCCESS`. | [Salida de `mvn test`](file:///home/yan2005dris-afk/.junie/sessions/session-261208-013201-1jcv/task-261208-013201-1i96/terminal-output/terminal-output-9429056306428226655.txt) |
| Diff whitespace | S1, S2, S3, S4 | No | `git diff --check` (cwd: `src/order-service`). | passed | Exit 0; sin salida. | No hay archivo de salida disponible. |
| Literales de contraseña en documentación | S4 | Sí | `grep_search(path="docs/architecture/RABBITMQ_TOPOLOGY.md", regex="sdcc_demo_change_me|admin_demo_change_me|replica_demo_change_me")`. | passed | Resultado reportado: no se encontraron coincidencias. | Salida de consola sin archivo vinculado. |
| Datos sensibles en publisher y logs | S2, S3 | Sí | `grep_search(path="src/order-service/src/main/java/com/distribuidos/order/outbox", regex="password|secret|token")`. | passed | Resultado reportado: no se encontraron coincidencias. | Salida de consola sin archivo vinculado. |
