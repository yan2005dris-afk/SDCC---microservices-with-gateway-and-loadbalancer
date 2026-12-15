# Guion individual · Gino · duración 2:30

**Tema:** Arquitectura, dominio (*Database-per-Service*), combinación REST + gRPC + RabbitMQ y flujo exitoso de Saga (P01)  
**Duración:** 2:30 min (0:00–2:30). El guion grupal (`GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md`) permanece sin cambios.

> Las líneas en cursiva entre corchetes son indicaciones de pantalla, no se dicen.

---

## 0:00 – 0:30 · Presentación y arquitectura general

*[Pantalla: diagrama de arquitectura general (Gateway → `order-service`, `inventory-service`, `payment-service` en Python, `fulfillment-service` en Go, PostgreSQL + RabbitMQ) + `docker compose ps` y tablero de Eureka en `http://localhost:8761`.]*

> Hola, soy Gino Bermúdez. Presentamos la evolución de nuestra plataforma de pedidos hacia una arquitectura distribuida orientada a eventos con servicios en Java, Python y Go.  
> En la capa de entrada, Spring Cloud Gateway expone un punto único en el puerto `8080` y utiliza Eureka para descubrir las instancias Java de `order-service` e `inventory-service`. Por su parte, los servicios políglotas —`payment-service` en Python y `fulfillment-service` en Go— se resuelven mediante el DNS interno de Docker Compose, sin depender de direcciones IP fijas.

## 0:30 – 1:05 · Propiedad de datos (*Database-per-Service*) y por qué REST + gRPC + RabbitMQ

*[Pantalla: esquema de las 4 bases de datos (`orders_db`, `inventory_db`, `payments_db`, `fulfillment_db`) y cuadro resumen de protocolos.]*

> Aplicamos estrictamente el patrón *Database-per-Service*: ningún servicio lee ni escribe tablas privadas de otro. `order-service` es dueño de los pedidos, el estado de la Saga, el Outbox y el Inbox en `orders_db`; `inventory-service` administra el stock en `inventory_db`; `payment-service` persiste los pagos en `payments_db`; y `fulfillment-service` registra la preparación en `fulfillment_db`.  
> Combinamos tres mecanismos de comunicación según cada necesidad: **REST** síncrono en el borde y en operaciones de reserva y cobro; **gRPC** sobre HTTP/2 y Protocol Buffers hacia Go para tener contratos fuertemente tipados y *deadlines* explícitos; y **RabbitMQ** con exchange durable `sdcc.orders.events` para desacoplar eventos asíncronos y absorber caídas temporales.

## 1:05 – 1:35 · Dominio y máquina de estados de la Saga

*[Pantalla: diagrama de estados/secuencia en `docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md` mostrando `STARTED → INVENTORY_RESERVED → PAYMENT_PENDING → PAYMENT_AUTHORIZED → FULFILLMENT_PENDING → COMPLETED`.]*

> `order-service` actúa como orquestador de la Saga. Todo pedido nace en estado no terminal `PENDING` con la Saga en `STARTED`, y solo avanza conforme cada servicio confirma su paso: reserva en inventario (`INVENTORY_RESERVED`), autorización de pago (`PAYMENT_PENDING` → `PAYMENT_AUTHORIZED`) y preparación en Go (`FULFILLMENT_PENDING`). Únicamente cuando todos los pasos concluyen, la Saga alcanza el estado terminal `COMPLETED` y el pedido pasa a `CONFIRMED`.

## 1:35 – 2:30 · Demo P01 · Flujo exitoso y trazabilidad con `correlationId`

*[Pantalla: terminal o Bruno ejecutando `POST /api/orders` contra `http://localhost:8080` con cabecera `X-Correlation-Id`, luego `GET /api/orders/{orderNumber}/saga`, y finalmente logs de `order-service` filtrados por ese `correlationId`.]*

> Ahora ejecutamos el escenario P01 en vivo. Envío un `POST /api/orders` a través del Gateway en el puerto `8080` incluyendo una cabecera `X-Correlation-Id` para trazar la operación de extremo a extremo.  
> El Gateway responde `201 Created` con el pedido en estado `CONFIRMED` y el precio autoritativo fijado por inventario. A continuación consulto `GET /api/orders/{orderNumber}/saga` y comprobamos que la Saga terminó en `COMPLETED` (`terminal: true`).  
> Finalmente, al revisar los logs del contenedor vemos el mismo `correlationId` acompañando cada transición de la Saga. Con la arquitectura, el dominio y el flujo exitoso validados, doy paso a mi compañero para revisar RabbitMQ, pagos y la compensación de inventario.
