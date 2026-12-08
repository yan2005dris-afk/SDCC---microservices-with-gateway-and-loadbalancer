#!/usr/bin/env bash
# Publishes a sample order.payment.requested.v1 event through the RabbitMQ
# management API, so the payment-service consumer can be exercised without a
# full order flow.
#
# Usage: scripts/payment/publish-sample-event.sh [routing_key] [order_number]
set -euo pipefail

exec python3 - "$@" <<'PY'
import base64
import json
import os
import sys
import urllib.parse
import urllib.request
import uuid
from datetime import datetime, timezone

routing_key = sys.argv[1] if len(sys.argv) > 1 else "order.payment.requested.v1"
order_number = (
    sys.argv[2] if len(sys.argv) > 2 else f"ORD-event-{int(datetime.now().timestamp())}"
)
exchange = os.environ.get("PAYMENT_EXCHANGE", "sdcc.orders.events")
mgmt = os.environ.get("RABBITMQ_MGMT_URL", "http://localhost:15672")
user = os.environ.get("RABBITMQ_USER", "sdcc_user")
password = os.environ.get("RABBITMQ_PASSWORD", "sdcc_demo_change_me")
vhost = os.environ.get("RABBITMQ_VHOST", "/")

event = {
    "eventId": str(uuid.uuid4()),
    "eventType": "order.payment.requested",
    "eventVersion": "v1",
    "occurredAt": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
    "correlationId": f"cid-{order_number}",
    "aggregateId": order_number,
    "producer": "script",
    "payload": {
        "orderNumber": order_number,
        "customerEmail": "demo@example.invalid",
        "amount": 3799.98,
        "currency": "USD",
    },
}
body = json.dumps(
    {
        "properties": {},
        "routing_key": routing_key,
        "payload": json.dumps(event),
        "payload_encoding": "string",
    }
).encode()
url = (
    f"{mgmt}/api/exchanges/{urllib.parse.quote(vhost, safe='')}/{exchange}/publish"
)
token = base64.b64encode(f"{user}:{password}".encode()).decode()
request = urllib.request.Request(
    url, data=body, headers={"Content-Type": "application/json", "Authorization": f"Basic {token}"}
)
with urllib.request.urlopen(request) as response:
    print(response.status, response.read().decode())
PY
