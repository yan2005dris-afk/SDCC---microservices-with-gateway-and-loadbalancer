---
marp: true
theme: default
paginate: true
header: 'Servicio de Python: payments'
footer: 'Aplicaciones Distribuidas · Reto Técnico Integrador'
---

<!--
Formato: Marp (renderiza a PDF/HTML). 8 slides, ~2:00.
Notas del expositor debajo de cada slide.
-->

# Servicio de Python: payments

**FastAPI · PostgreSQL · RabbitMQ**

[Integrante] · [Grupo]

> Nota: primer slide, 10 s. "Hola, soy X y me toca el servicio de pagos."

---

## Dónde encaja

- Servicio **B** de la arquitectura políglota (Python · FastAPI).
- **Dueño de sus datos:** `payments_db` (PostgreSQL).
- **REST** que consume Java.
- **RabbitMQ**: consumidor y productor de eventos.

```text
Java (Spring Boot) --REST--> payment-service (Python)
payment-service --eventos--> RabbitMQ --> otros servicios
```

> Nota (20 s): remarcar "cada servicio protege sus datos, nadie más escribe en payments_db".

---

## REST: Java → Python

| Método | Ruta | Resultado |
|---|---|---|
| POST | `/api/payments` | `200` autorizado · `402` rechazado |
| GET | `/api/payments/{orderNumber}` | `200` / `404` |

- Headers: `X-Correlation-Id`, `Idempotency-Key: <orderNumber>`.
- El `correlationId` viaja desde el Gateway → Java → Python.

> Nota (20 s): "Java nos llama cuando la Saga llega al paso de pago; el mismo cid permite seguir la operación en los logs".

---

## Demo REST

```bash
curl -s -X POST http://localhost:8084/api/payments \
  -H 'Content-Type: application/json' \
  -H 'X-Correlation-Id: video-pay-1' \
  -H 'Idempotency-Key: ORD-VIDEO-1' \
  -d '{"orderNumber":"ORD-VIDEO-1","amount":1899.99,
       "currency":"USD","simulateOutcome":"AUTHORIZE"}'
```

- Mostrar el `200` con `"status":"AUTHORIZED"`.
- Repetir con `simulateOutcome: "REJECT"` → `402 REJECTED`.

> Nota (20 s): señalar el `correlationId` en la respuesta.

---

## RabbitMQ: consumidor y productor

- Consume `orders.payment.queue`
  (`order.payment.requested`, `order.inventory.reserved`, `order.compensation.requested`).
- Publica en `sdcc.orders.events`:
  `order.payment.authorized.v1` / `order.payment.rejected.v1`.
- **ACK manual** tras persistir el efecto.
- Fallo no recuperable → **DLQ** (sin bucle de reencolado).

> Nota (20 s): "la entrega puede repetirse; el consumidor protege los efectos".

---

## Demo RabbitMQ

```bash
./scripts/payment/publish-sample-event.sh order.payment.requested.v1 ORD-VIDEO-EVT
docker compose logs --tail=15 payment-service
```

Esperado en el log:

```text
... event=order.payment.requested order=ORD-VIDEO-EVT action=authorized cid=...
... published eventId=... routingKey=order.payment.authorized.v1 cid=...
```

> Nota (20 s): mismo `cid` en el evento consumido y en el publicado.

---

## Idempotencia y persistencia

- `payments.order_number` **UNIQUE**.
- `payment_inbox_events.event_id` **UNIQUE**.

```bash
# mismo Idempotency-Key → mismo paymentId
curl -s -X POST http://localhost:8084/api/payments \
  -H 'Content-Type: application/json' -H 'Idempotency-Key: ORD-VIDEO-1' \
  -d '{"orderNumber":"ORD-VIDEO-1","amount":1899.99,"currency":"USD"}'

docker exec postgres-primary psql -U admin -d payments_db \
  -c "select order_number, status from payments;"
```

> Nota (20 s): "un mensaje repetido no cobra dos veces".

---

## Evidencias y cierre

| Prueba | Evidencia |
|---|---|
| P01 flujo exitoso | pedido CONFIRMED + pago AUTHORIZED |
| P04 duplicado | misma clave/eventId no duplica |
| P06 no procesable | NACK sin requeue → DLQ |

**Límites honestos:** la Saga es síncrona por REST; los eventos de pago se usan para observabilidad y reconciliación. Si RabbitMQ cae, el mensaje queda en la cola durable y se procesa al volver.

> Nota (20 s): cerrar y dar paso al siguiente integrante. Total ≈ 2:00.
