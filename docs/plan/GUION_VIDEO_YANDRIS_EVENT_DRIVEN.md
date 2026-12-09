# Guion individual · Yandris · Tramo 3 (3:30 – 5:30)

**Video:** guion grupal de 7:30 · `GUION_VIDEO_EVENT_DRIVEN_4_INTEGRANTES.md`
**Tema:** `fulfillment-service` (Go), gRPC, arquitectura hexagonal y Pact V4 — **P09 y P10**
**Duración:** 2:00 min · solo el texto que dices tú (los comandos están en la Parte 3 del guion grupal)

> Las líneas en cursiva entre corchetes son indicaciones de pantalla, no se dicen.
> Las frases de puente asumen que el tramo anterior ya explicó la Saga y RabbitMQ; al final hay variantes por si explicaron más o menos.

---

## 3:30 – 3:47 · Presentación y puente desde la Saga

*[Pantalla: árbol `src/fulfillment-service/` o el diagrama de arquitectura.]*

> Hola, soy Yandris Rivera. Me encargué de `fulfillment-service`: el servicio de preparación de pedidos en Go, con gRPC, arquitectura hexagonal y contratos Pact V4.
>
> Como ya vieron con la Saga, una orden puede compensarse cuando algo falla. Acá el reto es el opuesto: con tantos reintentos posibles en una red distribuida, preparar dos veces la misma orden no puede duplicar el efecto. Por eso todo el contrato está pensado alrededor de la idempotencia.

*[Si el tramo anterior ya explicó la idempotencia del Inbox, puedes resumir:]*
> Ya explicaron la idempotencia del lado de los consumidores; acá la aplico del lado del servidor gRPC: la misma llave, la misma orden, el mismo resultado.

## 3:47 – 4:07 · El contrato y por qué gRPC

*[Pantalla: `docs/api-contracts/proto/fulfillment.proto`.]*

> Este es `fulfillment.proto`, el contrato canónico que compartimos con `order-service`. `PrepareOrder` recibe el número de orden, el `correlationId` y los ítems, y devuelve un `fulfillmentId` con el estado. `GetPreparationStatus` es la consulta de reconciliación: si se pierde la respuesta por un timeout, puedo preguntar qué pasó con esa orden en vez de asumir.
>
> Elegimos gRPC y no REST para esta llamada interna porque acá el tipado importa: el contrato es el mismo para Java y Go, HTTP/2 multiplexa, Protobuf serializa binario y compacto, y los deadlines y el health check vienen incluidos en el protocolo.
>
> El código es hexagonal: dominio y puertos al centro, y adaptadores gRPC, PostgreSQL y RabbitMQ alrededor. Eso me deja probar el dominio sin levantar todo el stack.

## 4:07 – 4:42 · P09 en vivo: PrepareOrder, idempotencia, estado y base de datos

*[Pantalla: terminal con grpcurl + psql a `fulfillment_db`.]*

> Lanzo `PrepareOrder` para `ORD-P09-001`… y responde `PREPARATION_STATUS_READY` con un `fulfillmentId`.
>
> Ahora repito exactamente la misma llamada: mismo `fulfillmentId` y mismo `updatedAt`. No creó otra preparación; el reintento fue idempotente.
>
> Consulto `GetPreparationStatus` por número de orden y confirma el mismo estado.
>
> Y si voy directo a la base, `fulfillment_db`, la fila existe una sola vez, con su estado `READY` y su `correlationId`. El fulfillment y el evento de salida se guardan en la misma transacción local en PostgreSQL: o queda todo, o no queda nada.

## 4:42 – 4:55 · Pact V4

*[Pantalla: `go test -v ./...`.]*

> Por último, los contratos: `go test -v ./...` corre las pruebas de Pact V4 sobre los eventos `order.fulfillment.completed.v1` y `order.fulfillment.failed.v1`, sin levantar todo el sistema. Todo en verde.

## 4:55 – 5:25 · P10 en vivo: caída, error sin falso éxito y recuperación

*[Pantalla: terminal con `docker compose stop` / `start` + health check.]*

> Ahora el escenario de caída. Detengo `fulfillment-service` con `docker compose stop`.
>
> Intento `PrepareOrder` con un deadline corto… y falla con error de conexión, `Unavailable`. Lo importante es lo que **no** pasa: no devuelve un `READY` falso. Si el servicio no está, la llamada lo dice.
>
> Lo reinicio… y consulto el health check hasta que responde `SERVING`. Recién ahí repito `PrepareOrder`: ahora sí, `READY`.
>
> Y si la respuesta se hubiera perdido entre la caída y el reinicio, `GetPreparationStatus` es la herramienta: pregunto por la orden en vez de asumir.

## 5:25 – 5:30 · Cierre y paso al siguiente tramo

> En resumen: contrato tipado con gRPC, idempotencia por número de orden, persistencia transaccional en `fulfillment_db` y recuperación observable por health check. Ahora [Nombre 4] sigue con el Outbox transaccional: cómo sale ese evento de la base hacia RabbitMQ.

---

## Ampliaciones opcionales (si te sobra tiempo)

- > Un detalle: el `correlationId` viaja como metadato gRPC y termina en los logs y en la fila de PostgreSQL. Eso hace rastreable una orden en todo el sistema.
- > La llave de idempotencia es el `orderNumber`, no el `fulfillmentId`: si `order-service` reintenta por timeout, obtiene el mismo resultado aunque no conozca el id.
- > Si el servicio estuviera colgado en vez de caído, el deadline cortaría la llamada con `DeadlineExceeded`; el cliente igual nunca recibe un éxito falso.
- > Pact V4 valida los eventos entre `fulfillment`, `order` y `payment` sin levantar el stack completo; por eso es una prueba de contrato y no de integración.
- > El health check es parte de gRPC, no un endpoint REST aparte; por eso el reinicio se verifica con la misma herramienta que las llamadas.

## Puentes alternativos según lo que ya hayan explicado

- Si ya explicaron REST vs gRPC:
  > Ya vieron por qué combinamos REST, gRPC y RabbitMQ; acá me enfoco solo en la llamada gRPC entre `order-service` y `fulfillment-service`.
- Si ya mostraron el proto:
  > Como el contrato ya lo presentaron, solo recuerdo lo importante: `PrepareOrder` es idempotente y `GetPreparationStatus` reconcilia.
- Si no explicaron la Saga:
  > Cuando una orden se compensa, el stock se libera; en fulfillment el objetivo es que el reintento no prepare dos veces la misma orden.
- Para cerrar:
  > Ese evento que acabo de guardar en la misma transacción es justo el que el siguiente tramo va a llevar con el Outbox hasta RabbitMQ.
