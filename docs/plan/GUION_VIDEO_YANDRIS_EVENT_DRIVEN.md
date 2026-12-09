# Guion individual · Yandris · duración 3:00

**Tema:** `fulfillment-service` (Go), gRPC, PostgreSQL, RabbitMQ y Pact V4 — introducción, P09 y P10
**Duración:** 3:00 min (0:00–3:00). El guion grupal permanece sin cambios.

> Las líneas en cursiva entre corchetes son indicaciones de pantalla, no se dicen. Las terminales y resultados de P09/P10 son una referencia visual animada, no una captura en vivo.

---

## 0:00 – 0:25 · ¿Qué es Fulfillment?

*[Pantalla: `fulfillment-service` en Go y ejemplo `ORD-123` con resultados `READY` o `FAILED` marcados como simulados.]*

> Hola, soy Yandris Rivera. Fulfillment es el microservicio en Go que prepara pedidos y registra el resultado de esa preparación. Pensemos en `ORD-123`, con dos unidades de un producto: el ejemplo puede terminar `READY` si se prepara correctamente o `FAILED` si no puede completarse. Estos estados son ilustrativos; no estamos mostrando una ejecución real.

## 0:25 – 0:45 · ¿Cómo se comunica?

*[Pantalla: cliente → gRPC → Fulfillment → PostgreSQL; Fulfillment ↔ RabbitMQ para eventos.]*

> En el diagrama, una solicitud llega por gRPC y el estado queda en PostgreSQL. Order es dueño del pedido; Fulfillment conserva el resultado de preparación. RabbitMQ participa en el intercambio de eventos. El cliente que se ve aquí es genérico: no estamos demostrando una llamada en vivo de la Saga a Fulfillment.

## 0:45 – 1:10 · ¿Cómo funciona gRPC?

*[Pantalla: solicitud y respuesta entre `grpcurl` como cliente de demo y el servidor Go; etiquetas HTTP/2 y Protobuf.]*

> gRPC permite que un cliente invoque un método definido por el servidor. La petición y la respuesta siguen un contrato tipado compartido: Protobuf define sus datos y HTTP/2 transporta la llamada. En esta demo usaré `grpcurl` como cliente para mostrar ese intercambio; no es una integración en vivo desde `order-service` ni desde la Saga.

## 1:10 – 1:30 · Leer `fulfillment.proto`

*[Pantalla: resaltar `PrepareOrder`, `GetPreparationStatus`, datos de entrada y estados de salida.]*

> En `fulfillment.proto`, `PrepareOrder` recibe el número de orden, el `correlation_id` y los ítems; devuelve un id de preparación y su estado. `GetPreparationStatus` permite consultar ese estado después. Para nuestro ejemplo, seguimos `ORD-123` hasta un resultado `READY` o `FAILED`.

## 1:30 – 2:15 · P09 · preparación idempotente

*[Pantalla: terminal animada con la etiqueta «REFERENCIA · NO EN VIVO», `grpcurl` y consulta a `fulfillment_db`.]*

> Ahora vemos P09 como referencia visual. Uso `grpcurl` como cliente de la demo para enviar `PrepareOrder` con `ORD-P09-001`; el resultado mostrado es `READY` con un `fulfillmentId`. Repito la misma petición y aparece el mismo identificador: el reintento no crea una segunda preparación. Consulto `GetPreparationStatus` y confirmo el estado; en `fulfillment_db` se muestra una sola fila. Al final aparecen las verificaciones de contratos Pact V4 para los mensajes de fulfillment. Todo lo que ven en esta terminal está animado, no ejecutándose en vivo.

## 2:15 – 3:00 · P10 · caída y recuperación

*[Pantalla: terminal animada con la etiqueta «REFERENCIA · NO EN VIVO», caída, error y health check.]*

> En P10, la referencia visual muestra `fulfillment-service` detenido. El cliente de demo intenta `PrepareOrder` y recibe `Unavailable` —o `DeadlineExceeded` si vence el plazo—, nunca un `READY` falso. Después se muestra el reinicio y el health check en `SERVING`. Si una respuesta se hubiera perdido, `GetPreparationStatus` sirve para consultar la orden en vez de asumir el resultado. En resumen: contrato tipado, reintento idempotente, persistencia del estado y recuperación observable. El guion grupal no se modifica.
