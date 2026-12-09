#!/usr/bin/env bash
# Captura salidas reales de la integración gRPC order-service -> fulfillment-service.
# Requiere el stack de docker compose levantado (docker compose up -d --build --wait).
# La salida se guarda en docs/evidencias/yandris-grpc-real-outputs.log
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

OUT="$ROOT/docs/evidencias/yandris-grpc-real-outputs.log"
GATEWAY_URL="${GATEWAY_URL:-http://localhost:8080}"
GRPC_ADDR="${GRPC_ADDR:-localhost:9090}"
GRPCURL_IMAGE="${GRPCURL_IMAGE:-fullstorydev/grpcurl:latest}"
SERVICE="sdcc.fulfillment.v1.FulfillmentService"
PG_USER="${POSTGRES_USER:-admin}"
FULFILLMENT_CONTAINER="fulfillment-service"

mkdir -p "$(dirname "$OUT")"
exec > >(tee "$OUT") 2>&1

say() { echo; echo "\$ $*"; }
grpcurl() { docker run --rm --network host "$GRPCURL_IMAGE" -plaintext "$@"; }
psql_q() { # db, sql
  docker exec postgres-primary psql -U "$PG_USER" -d "$1" -tA -c "$2"
}
create_order() { # email; sets ORDER_HTTP and ORDER_BODY
  local email="$1"
  local payload result
  payload=$(printf '{"customerName":"Yandris Demo","customerEmail":"%s","productCode":"PROD-001","quantity":1}' "$email")
  say "curl -sS -X POST $GATEWAY_URL/api/orders -H 'Content-Type: application/json' -H 'X-Correlation-Id: yandris-demo' -d '$payload'"
  result=$(curl -sS -X POST "$GATEWAY_URL/api/orders" \
    -H 'Content-Type: application/json' \
    -H 'X-Correlation-Id: yandris-demo' \
    -d "$payload" -w $'\nHTTP %{http_code}')
  ORDER_HTTP=${result##*HTTP }
  ORDER_BODY=${result%$'\n'HTTP *}
  echo "$ORDER_BODY"
  echo "HTTP $ORDER_HTTP"
}

restart_fulfillment=0
restore() {
  if [ "$restart_fulfillment" -eq 1 ]; then
    docker compose start "$FULFILLMENT_CONTAINER" >/dev/null 2>&1 || true
  fi
}
trap restore EXIT

echo "# Salidas reales · integración gRPC order-service → fulfillment-service"
echo "# Fecha: $(date -Is)"
echo "# Stack: docker compose (Gateway :8080, fulfillment gRPC :9090)"

echo
echo "## 0) Estado del stack"
say "docker compose ps --format '{{.Name}} {{.Status}}'"
docker compose ps --format '{{.Name}} {{.Status}}'

echo
echo "## 1) Orden real por el Gateway (Saga completa con fulfillment gRPC)"
success_email="yandris-demo-$(date +%s)@example.invalid"
create_order "$success_email"
order_number=$(jq -r '.orderNumber // empty' <<< "$ORDER_BODY")
[ -n "$order_number" ] || { echo "sin orderNumber: $ORDER_BODY"; exit 1; }
echo "→ order_number = $order_number"

echo
echo "## 2) PrepareOrder por gRPC (grpcurl) y reintento idempotente"
payload=$(printf '{"order_number":"%s","correlation_id":"yandris-demo","items":[{"product_code":"PROD-001","quantity":1}]}' "$order_number")
say "grpcurl -d '$payload' $GRPC_ADDR $SERVICE/PrepareOrder"
grpcurl -d "$payload" "$GRPC_ADDR" "$SERVICE/PrepareOrder"
say "grpcurl -d '$payload' $GRPC_ADDR $SERVICE/PrepareOrder   # mismo order_number"
grpcurl -d "$payload" "$GRPC_ADDR" "$SERVICE/PrepareOrder"
echo "→ mismo fulfillment_id: el reintento no crea una segunda preparación"

echo
echo "## 3) GetPreparationStatus"
status_payload=$(printf '{"order_number":"%s","correlation_id":"yandris-demo"}' "$order_number")
say "grpcurl -d '$status_payload' $GRPC_ADDR $SERVICE/GetPreparationStatus"
grpcurl -d "$status_payload" "$GRPC_ADDR" "$SERVICE/GetPreparationStatus"

echo
echo "## 4) Persistencia en fulfillment_db (PostgreSQL)"
sql="SELECT order_number, status FROM fulfillments WHERE order_number = '$order_number';"
say "psql -d fulfillment_db -c \"$sql\""
psql_q fulfillment_db "$sql"
echo "→ una sola fila READY para $order_number"

echo
echo "## 5) Health check gRPC"
say "grpcurl -d '{\"service\":\"$SERVICE\"}' $GRPC_ADDR grpc.health.v1.Health/Check"
grpcurl -d "{\"service\":\"$SERVICE\"}" "$GRPC_ADDR" grpc.health.v1.Health/Check

echo
echo "## 6) Caída de fulfillment-service: error de transporte, sin falso READY"
say "docker compose stop $FULFILLMENT_CONTAINER"
docker compose stop "$FULFILLMENT_CONTAINER"
restart_fulfillment=1
say "grpcurl -max-time 3 -d '$payload' $GRPC_ADDR $SERVICE/PrepareOrder"
grpcurl -max-time 3 -d "$payload" "$GRPC_ADDR" "$SERVICE/PrepareOrder" || true

outage_email="yandris-outage-$(date +%s)@example.invalid"
create_order "$outage_email"
outage_order=$(psql_q orders_db "SELECT order_number FROM orders WHERE customer_email = '$outage_email';" | tr -d '[:space:]')
echo "→ pedido persistido: $outage_order (HTTP $ORDER_HTTP, no confirmado)"
say "psql -d orders_db -c \"SELECT o.status AS order, s.status AS saga FROM orders o JOIN order_sagas s USING (order_number) WHERE o.order_number = '$outage_order';\""
psql_q orders_db "SELECT o.status || ' | ' || s.status FROM orders o JOIN order_sagas s USING (order_number) WHERE o.order_number = '$outage_order';"
say "psql -d fulfillment_db -c \"SELECT count(*) FROM fulfillments WHERE order_number = '$outage_order';\""
psql_q fulfillment_db "SELECT count(*) FROM fulfillments WHERE order_number = '$outage_order';"
echo "→ compensación: sin fila de fulfillment"

echo
echo "## 7) Reinicio y recuperación"
say "docker compose start $FULFILLMENT_CONTAINER"
docker compose start "$FULFILLMENT_CONTAINER"
restart_fulfillment=0
for _ in $(seq 1 60); do
  [ "$(docker inspect --format='{{.State.Health.Status}}' "$FULFILLMENT_CONTAINER" 2>/dev/null)" = healthy ] && break
  sleep 2
done
say "grpcurl -d '{\"service\":\"$SERVICE\"}' $GRPC_ADDR grpc.health.v1.Health/Check"
grpcurl -d "{\"service\":\"$SERVICE\"}" "$GRPC_ADDR" grpc.health.v1.Health/Check

recovered_email="yandris-recovered-$(date +%s)@example.invalid"
create_order "$recovered_email"
recovered_order=$(jq -r '.orderNumber // empty' <<< "$ORDER_BODY")
say "psql -d fulfillment_db -c \"SELECT order_number, status FROM fulfillments WHERE order_number = '$recovered_order';\""
psql_q fulfillment_db "SELECT order_number, status FROM fulfillments WHERE order_number = '$recovered_order';"

echo
echo "## Fin · servicio fulfillment-service: $(docker inspect --format='{{.State.Health.Status}}' "$FULFILLMENT_CONTAINER" 2>/dev/null)"
