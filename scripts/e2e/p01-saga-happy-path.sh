#!/usr/bin/env sh
# ==============================================================================
# P01-saga: flujo exitoso de la Saga
#   pedido -> reserva de inventario -> pago autorizado -> fulfillment preparado -> COMPLETED
#
# Requiere la stack levantada y healthy:
#   docker compose up -d --build --wait
#
# Variables: GATEWAY_URL, TIMEOUT_S, CID
# ==============================================================================
set -eu

GATEWAY_URL="${GATEWAY_URL:-http://localhost:8080}"
TIMEOUT_S="${TIMEOUT_S:-60}"
CID="${CID:-p01-$(date +%s)}"
PRODUCT_CODE="${PRODUCT_CODE:-PROD-001}"

pass() { echo "  [OK]   $*"; }
fail() { echo "  [FAIL] $*" >&2; exit 1; }

json_field() { # body key
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$1" | jq -r ".$2 // empty" 2>/dev/null
  else
    printf '%s' "$1" \
      | grep -o "\"$2\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" \
      | head -1 | sed 's/.*"\([^"]*\)"$/\1/'
  fi
}

wait_http_ok() { # url
  deadline=$(( $(date +%s) + TIMEOUT_S ))
  while [ "$(date +%s)" -lt "$deadline" ]; do
    if curl -fs -o /dev/null "$1" 2>/dev/null; then return 0; fi
    sleep 2
  done
  return 1
}

create_order() {
  response=$(curl -sS -w '\n%{http_code}' -X POST "$GATEWAY_URL/api/orders" \
    -H 'Content-Type: application/json' \
    -H "X-Correlation-Id: $CID" \
    -d "{\"customerName\":\"P01 Saga\",\"customerEmail\":\"p01@example.invalid\",\"productCode\":\"$PRODUCT_CODE\",\"quantity\":1}" || true)
  code=$(printf '%s\n' "$response" | tail -1)
  body=$(printf '%s\n' "$response" | sed '$d')
  case "$code" in
    201|202) ;;
    *) fail "crear pedido devolvió HTTP $code: $body" ;;
  esac
  order_number=$(json_field "$body" orderNumber)
  [ -n "$order_number" ] || fail "la respuesta no trajo orderNumber: $body"
  pass "pedido creado orderNumber=$order_number (HTTP $code)"
}

poll_saga() { # orderNumber
  deadline=$(( $(date +%s) + TIMEOUT_S ))
  status=""
  while [ "$(date +%s)" -lt "$deadline" ]; do
    body=$(curl -fs "$GATEWAY_URL/api/orders/$1/saga" 2>/dev/null || true)
    status=$(json_field "$body" status)
    terminal=$(printf '%s' "$body" | grep -o '"terminal"[[:space:]]*:[[:space:]]*[a-z]*' | grep -o 'true\|false' | head -1)
    case "$status" in
      COMPLETED) pass "saga COMPLETED"; return 0 ;;
      COMPENSATED|FAILED)
        reason=$(json_field "$body" failureReason)
        fail "saga terminó en $status ($reason)" ;;
    esac
    [ "$terminal" = "true" ] && fail "saga terminal sin éxito: status=$status body=$body"
    sleep 2
  done
  fail "timeout esperando COMPLETED (último status=${status:-desconocido})"
}

assert_logs() {
  logs=$(docker compose logs --since 2m --no-color \
    order-service-1 order-service-2 payment-service fulfillment-service 2>/dev/null \
    | grep -F "cid=$CID" || true)
  for service in order-service payment-service fulfillment-service; do
    count=$(printf '%s\n' "$logs" | grep -cF "$service" || true)
    [ "$count" -gt 0 ] || fail "sin logs cid=$CID en $service"
    pass "logs cid=$CID en $service ($count líneas)"
  done
}

dlq_count() {
  messages=$(docker compose exec -T rabbitmq rabbitmqctl list_queues name messages 2>/dev/null \
    | awk '$1=="orders.dlq"{print $2}')
  echo "${messages:-0}"
}

assert_no_dlq_growth() { # baseline
  final=$(dlq_count)
  [ "$final" -le "$1" ] || fail "orders.dlq creció de $1 a $final"
  pass "orders.dlq sin crecimiento ($1 → $final)"
}

main() {
  echo "P01-saga  cid=$CID  gateway=$GATEWAY_URL"
  wait_http_ok "$GATEWAY_URL/actuator/health" || fail "el Gateway no respondió en ${TIMEOUT_S}s"
  pass "Gateway disponible"
  dlq_baseline=$(dlq_count)
  create_order
  poll_saga "$order_number"
  assert_logs
  assert_no_dlq_growth "$dlq_baseline"
  echo "PASS  orderNumber=$order_number  cid=$CID"
}

main
