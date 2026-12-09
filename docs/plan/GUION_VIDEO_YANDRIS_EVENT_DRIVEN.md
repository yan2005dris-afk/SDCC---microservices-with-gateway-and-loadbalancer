# Guion individual · Yandris · duración 3:00

**Tema:** `fulfillment-service` (Go), gRPC, PostgreSQL, RabbitMQ y Pact V4 — introducción, P09 y P10
**Duración:** 3:00 min (0:00–3:00). El guion grupal permanece sin cambios.

> Las líneas en cursiva entre corchetes son indicaciones de pantalla, no se dicen. Las terminales de P09/P10 reproducen **salidas reales capturadas** en `docs/evidencias/yandris-grpc-real-outputs.log`; la animación no es una reproducción en vivo.

---

## 0:00 – 0:25 · ¿Qué es Fulfillment?

*[Pantalla: `fulfillment-service` en Go y ejemplo `ORD-123` con resultados `READY` o `FAILED` marcados como ejemplo.]*

> Hola, soy Yandris Rivera. Fulfillment es el microservicio en Go que prepara pedidos y registra el resultado de esa preparación. Pensemos en `ORD-123`, con dos unidades de un producto: el ejemplo puede terminar `READY` si se prepara correctamente o `FAILED` si no puede completarse. Este ejemplo es ilustrativo; las salidas reales llegan en P09 y P10.

## 0:25 – 0:45 · ¿Cómo se comunica?

*[Pantalla: cliente → gRPC → Fulfillment → PostgreSQL; Fulfillment ↔ RabbitMQ para eventos.]*

> En el diagrama, una solicitud llega por gRPC y el estado queda en PostgreSQL. Order es dueño del pedido; Fulfillment conserva el resultado de preparación. RabbitMQ participa en el intercambio de eventos. Order-service ya integra el cliente gRPC real hacia Fulfillment: lo que verán animado son salidas capturadas, no una ejecución en vivo.

## 0:45 – 1:10 · ¿Cómo funciona gRPC?

*[Pantalla: solicitud y respuesta entre `grpcurl` como cliente de demo y el servidor Go; etiquetas HTTP/2 y Protobuf.]*

> gRPC permite que un cliente invoque un método definido por el servidor. La petición y la respuesta siguen un contrato tipado compartido: Protobuf define sus datos y HTTP/2 transporta la llamada. En esta demo usaré `grpcurl` como cliente para mostrar ese intercambio; la integración de la Saga ya existe en el sistema, pero aquí la muestro con una herramienta de línea de comandos.

## 1:10 – 1:30 · Leer `fulfillment.proto`

*[Pantalla: resaltar `PrepareOrder`, `GetPreparationStatus`, datos de entrada y estados de salida.]*

> En `fulfillment.proto`, `PrepareOrder` recibe el número de orden, el `correlation_id` y los ítems; devuelve un id de preparación y su estado. `GetPreparationStatus` permite consultar ese estado después. Para nuestro ejemplo, seguimos `ORD-123` hasta un resultado `READY` o `FAILED`.

## 1:30 – 2:15 · P09 · preparación idempotente

*[Pantalla: terminal animada con la etiqueta «SALIDA REAL CAPTURADA · NO EN VIVO», `grpcurl` y consulta a `fulfillment_db`.]*

> Ahora vemos P09 con salidas reales. Primero creo una orden por el Gateway: responde `HTTP 201`, estado `CONFIRMED` y total `1899.99`, con el número `ORD-FCF06879AAD8`. Luego uso `grpcurl` para enviar `PrepareOrder` con ese `order_number`: el servicio devuelve `fulfillmentId` `be960cf8-9f57-4763-a546-8f3849f87562` y `PREPARATION_STATUS_READY`. Repito exactamente la misma petición y el identificador no cambia: el reintento no crea una segunda preparación. Consulto `GetPreparationStatus` y confirmo `READY`; en `fulfillment_db` aparece una sola fila `ORD-FCF06879AAD8 | READY`. El health check gRPC responde `SERVING`. La terminal está animada, pero cada línea proviene de esa captura.

## 2:15 – 3:00 · P10 · caída y recuperación

*[Pantalla: terminal animada con la etiqueta «SALIDA REAL CAPTURADA · NO EN VIVO», caída, error y health check.]*

> En P10 detengo `fulfillment-service`. `grpcurl` intenta `PrepareOrder` y recibe `connection refused` con código `Unavailable`, nunca un `READY` falso. Creo otra orden con el servicio caído: responde `HTTP 422` con «Pedido compensado (COMPENSATED)» porque el resultado no se confirmó `READY` tras `DEADLINE_EXCEEDED`. En `orders_db` la orden queda `CANCELLED` y la saga `COMPENSATED`, sin ninguna fila de fulfillment. Después reinicio el servicio, el health check vuelve a `SERVING` y una nueva orden `ORD-5FEC10E7B418` queda `CONFIRMED` con su fila `READY`. En resumen: contrato tipado, reintento idempotente, persistencia del estado y recuperación observable. El guion grupal no se modifica.
