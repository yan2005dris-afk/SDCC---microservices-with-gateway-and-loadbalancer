# payment-service

Servicio Python (FastAPI) de pagos simulados para la Saga de pedidos. Persiste en
`payments_db` y participa en RabbitMQ según el contrato de
`docs/architecture/SAGA_DOMAIN_AND_CONTRACTS.md`.

## Endpoints

- `POST /api/payments` — autoriza o rechaza un pago.
  - Cabeceras: `X-Correlation-Id`, `Idempotency-Key: <orderNumber>`.
  - `200 AUTHORIZED` / `402 REJECTED`.
- `GET /api/payments/{orderNumber}` — `200` o `404`.
- `GET /health` — liveness.

`simulateOutcome` (`AUTHORIZE` | `REJECT`) tiene precedencia sobre
`PAYMENT_FORCE_OUTCOME`; si ambos faltan, el resultado es `AUTHORIZE`.

## Eventos RabbitMQ

Consume `orders.payment.queue` (`order.inventory.reserved.v1`,
`order.payment.requested.v1`, `order.compensation.requested.v1`) y publica en
`sdcc.orders.events`:

- `order.payment.authorized.v1`
- `order.payment.rejected.v1`

La idempotencia usa `payment_inbox_events.event_id` (UNIQUE) y
`payments.order_number` (UNIQUE).

## Variables de entorno

| Variable | Default |
|----------|---------|
| `PAYMENT_DB_URL` | `postgresql://admin:...@localhost:5435/payments_db` |
| `RABBITMQ_HOST` / `PORT` / `USER` / `PASSWORD` / `VHOST` | `localhost` / `5672` / `guest` / `guest` / `/` |
| `PAYMENT_QUEUE` | `orders.payment.queue` |
| `PAYMENT_EXCHANGE` | `sdcc.orders.events` |
| `PAYMENT_FORCE_OUTCOME` | vacío (AUTHORIZE) |
| `PAYMENT_CONSUMER_ENABLED` | `true` |
| `PORT` | `8084` |

## Scripts

```bash
scripts/payment/authorize.sh   # 200 AUTHORIZED
scripts/payment/reject.sh      # 402 REJECTED
scripts/payment/publish-sample-event.sh [routing_key] [order_number]
```

## Tests

```bash
uv venv .venv && uv pip install --python .venv/bin/python -r requirements-dev.txt
.venv/bin/python -m pytest -q
```
