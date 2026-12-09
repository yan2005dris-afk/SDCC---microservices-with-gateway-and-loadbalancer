# Guion del video — "Servicio de Python: payments"

**Duración objetivo:** 2:00 (video total 5–8 min, 3 integrantes).
**Rama de referencia:** `feature/i5-payment-service`.

## Preparación (antes de grabar)

```bash
docker compose up -d
docker compose ps          # payment-service, postgres-primary y rabbitmq "healthy"
```

Terminal con letra grande, y abierto `http://localhost:15672` (RabbitMQ Management).

---

## 0:00 – 0:20 · Presentación

> "Hola, soy [nombre] y me toca el servicio de pagos, implementado en Python con FastAPI.
> Es el servicio B de la arquitectura políglota: expone una capacidad REST que consume Java, y además participa en RabbitMQ como consumidor y productor de eventos. Tiene su propia base de datos, `payments_db`, en PostgreSQL, así que es dueño de sus datos y nadie más escribe en sus tablas."

**Acción:** `docker compose ps payment-service` (mostrar healthy) y el árbol `src/payment-service/app`.

---

## 0:20 – 0:50 · REST Java → Python

> "Java nos llama por REST cuando la Saga llega al paso de pago. El endpoint es `POST /api/payments`, y le pasamos el número de pedido, el monto y un `correlationId`. Si el pago se autoriza, responde 200; si se rechaza, responde 402. También hay un `GET /api/payments/{orderNumber}` para consultar el estado."

**Acción:**
```bash
curl -s -X POST http://localhost:8084/api/payments \
  -H 'Content-Type: application/json' \
  -H 'X-Correlation-Id: video-pay-1' \
  -H 'Idempotency-Key: ORD-VIDEO-1' \
  -d '{"orderNumber":"ORD-VIDEO-1","customerEmail":"demo@example.invalid","amount":1899.99,"currency":"USD","simulateOutcome":"AUTHORIZE"}'
```
> "Fíjense en el `correlationId`: es el mismo que viaja desde el Gateway, así que en los logs podemos seguir una operación completa entre Java y Python."

---

## 0:50 – 1:20 · RabbitMQ: consumidor y productor

> "Además de REST, el servicio consume la cola `orders.payment.queue`. Cuando llega `order.payment.requested`, procesa el pago y publica `order.payment.authorized.v1` o `order.payment.rejected.v1` en el exchange `sdcc.orders.events`. Usa ACK manual: solo confirma el mensaje después de persistir el efecto. Si algo falla de forma no recuperable, el mensaje va a la DLQ en lugar de reencolarse para siempre."

**Acción:**
```bash
./scripts/payment/publish-sample-event.sh order.payment.requested.v1 ORD-VIDEO-EVT
docker compose logs --tail=15 payment-service
```
> "En el log ven `event=order.payment.requested action=authorized cid=...` y luego `published ... routingKey=order.payment.authorized.v1`: el mismo `cid` del evento."

---

## 1:20 – 1:40 · Idempotencia y persistencia

> "La entrega de mensajes puede repetirse, así que protegemos los efectos: `order_number` es único en `payments`, y en `payment_inbox_events` es único el `eventId`. Si el mismo evento llega dos veces, se descarta sin volver a cobrar."

**Acción:**
```bash
# misma Idempotency-Key: devuelve el mismo paymentId
curl -s -X POST http://localhost:8084/api/payments -H 'Content-Type: application/json' \
  -H 'Idempotency-Key: ORD-VIDEO-1' \
  -d '{"orderNumber":"ORD-VIDEO-1","amount":1899.99,"currency":"USD"}'

docker exec postgres-primary psql -U admin -d payments_db \
  -c "select order_number, status from payments;"
```

---

## 1:40 – 2:00 · Cierre y límites

> "En resumen: Python expone REST, consume y publica eventos con idempotencia y ACK manual, y guarda su propio estado.
> Un límite honesto: la Saga actual es síncrona por REST, así que los eventos de pago se usan para observabilidad y reconciliación; no re-direigen la Saga. Y si RabbitMQ cae, el mensaje queda pendiente en la cola durable y se procesa al volver.
> Gracias."

---

## Evidencias que cubre este bloque

| Prueba del reto | Evidencia |
|---|---|
| P01 flujo exitoso | pedido CONFIRMED + pago AUTHORIZED (`GET /api/payments/{orderNumber}`) |
| P04 entrega duplicada | misma `Idempotency-Key`/`eventId` no duplica |
| P06 mensaje no procesable | NACK sin requeue → DLQ |
| Consumidor Python | `orders.payment.queue` procesando evento de muestra |
| Productor Python | `order.payment.authorized.v1` publicado con envelope |

> Nota: `http://localhost:8084` es acceso directo para inspección; el camino de negocio Java → Python ocurre dentro de `order-service` → `payment-service`.
