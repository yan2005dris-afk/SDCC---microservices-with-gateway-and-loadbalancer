#!/usr/bin/env bash
# ==============================================================================
# SMOKE TEST DE INFRAESTRUCTURA (Docker Compose)
# ==============================================================================
# Verifica de extremo a extremo lo que un healthcheck no puede comprobar:
#   1. Primario con 2 réplicas en streaming (credenciales, rol replicator, pg_hba.conf).
#   2. Réplicas en modo recuperación y de solo lectura.
#   3. Datos del primario presentes en las réplicas.
#   4. Lecturas ordinarias del Gateway servidas desde REPLICA_1 y REPLICA_2.
#
# Requisito: el clúster ya levantado y healthy:
#   docker compose up -d --build --wait
#
# Uso:  ./scripts/ci/compose-smoke.sh
# Lo ejecuta también .github/workflows/ci-compose-smoke.yml.
# ==============================================================================
set -euo pipefail

PG_ADMIN_USER="${POSTGRES_USER:-admin}"
GATEWAY_URL="${GATEWAY_URL:-http://localhost:8080}"
REPLICAS=(postgres-replica1 postgres-replica2)
EXPECTED_REPLICAS=${#REPLICAS[@]}

pass() { echo "  [OK]   $*"; }
fail() { echo "  [FAIL] $*" >&2; exit 1; }

psql_in() { # contenedor, base, sql
  docker exec "$1" psql -U "$PG_ADMIN_USER" -d "$2" -tAc "$3"
}

echo "1) Replicación en el primario"
streaming=$(psql_in postgres-primary postgres \
  "SELECT count(*) FROM pg_stat_replication WHERE state = 'streaming'")
[ "$streaming" -eq "$EXPECTED_REPLICAS" ] \
  && pass "$streaming réplicas en streaming" \
  || fail "se esperaban $EXPECTED_REPLICAS réplicas en streaming, hay $streaming"

echo "2) Réplicas en recuperación y de solo lectura"
for replica in "${REPLICAS[@]}"; do
  [ "$(psql_in "$replica" postgres "SELECT pg_is_in_recovery()")" = "t" ] \
    && pass "$replica en modo recuperación" \
    || fail "$replica no está en modo recuperación"
  if docker exec "$replica" psql -U "$PG_ADMIN_USER" -d inventory_db \
      -c "UPDATE inventory_products SET stock = stock" >/dev/null 2>&1; then
    fail "$replica aceptó una escritura"
  fi
  pass "$replica rechaza escrituras"
done

echo "3) Datos replicados"
for replica in "${REPLICAS[@]}"; do
  count=$(psql_in "$replica" inventory_db "SELECT count(*) FROM inventory_products")
  [ "$count" -ge 5 ] \
    && pass "$replica tiene $count productos" \
    || fail "$replica tiene $count productos (se esperaban >= 5)"
done

echo "4) Lecturas por el Gateway desde réplicas"
# Eureka y la caché del LoadBalancer tardan unos segundos tras el healthy.
for attempt in $(seq 1 30); do
  curl -fs -o /dev/null "$GATEWAY_URL/api/orders" && break
  [ "$attempt" -eq 30 ] && fail "el Gateway no enruta /api/orders tras 150 s"
  sleep 5
done
nodes=""
for _ in $(seq 1 10); do
  node=$(curl -fs -D - -o /dev/null "$GATEWAY_URL/api/orders" \
    | grep -i '^X-Database-Node:' | awk '{print $2}' | tr -d '\r') || true
  nodes="$nodes $node"
done
echo "       nodos observados:$nodes"
for expected in REPLICA_1 REPLICA_2; do
  echo "$nodes" | grep -q "$expected" \
    && pass "lecturas servidas por $expected" \
    || fail "ninguna lectura servida por $expected"
done

echo "5) Aptitud de las réplicas según order-service (ORD-02)"
# Sondeo cada 2 s y rejoin-threshold 2: tras el arranque, ambas réplicas deben quedar UP
# (en recuperación + streaming + lag bajo) y en rotación.
ORDER_URL="${ORDER_URL:-http://localhost:8081}"
for attempt in $(seq 1 15); do
  health=$(curl -fs "$ORDER_URL/actuator/health" || true)
  ok=1
  for replica in REPLICA_1 REPLICA_2; do
    echo "$health" | grep -qE "\"$replica\":\{\"inRotation\":true,\"state\":\"UP\"" || ok=0
  done
  [ "$ok" -eq 1 ] && break
  [ "$attempt" -eq 15 ] && fail "las réplicas no figuran UP y en rotación: $health"
  sleep 2
done
for replica in REPLICA_1 REPLICA_2; do pass "$replica UP (streaming) y en rotación"; done

echo "6) Topología de reintentos RabbitMQ"
exchanges=$(docker exec rabbitmq rabbitmqctl -q list_exchanges -p "${RABBITMQ_VHOST:-/}" name)
grep -Fxq sdcc.orders.retry <<< "$exchanges" || fail "falta el exchange sdcc.orders.retry"
queues=$(docker exec rabbitmq rabbitmqctl -q list_queues -p "${RABBITMQ_VHOST:-/}" name)
for queue in orders.payment.retry.queue orders.fulfillment.retry.queue orders.saga.events.retry.queue; do
  grep -Fxq "$queue" <<< "$queues" || fail "falta la cola $queue"
done
pass "exchange y tres colas de reintentos disponibles"

echo "7) Preparación gRPC real, compensación y recuperación"
FULFILLMENT_CONTAINER=fulfillment-service
fulfillment_health=$(docker inspect --format='{{.State.Health.Status}}' "$FULFILLMENT_CONTAINER")
[ "$fulfillment_health" = healthy ] \
  || fail "fulfillment-service no estaba healthy: $fulfillment_health"

restart_fulfillment=0
restart_fulfillment_on_exit() {
  if [ "$restart_fulfillment" -eq 1 ]; then
    docker start "$FULFILLMENT_CONTAINER" >/dev/null 2>&1 || true
  fi
}
trap restart_fulfillment_on_exit EXIT

create_order() { # email, correlation ID; exports ORDER_HTTP and ORDER_BODY
  local email="$1" correlation_id="$2" payload result
  payload=$(printf \
    '{"customerName":"Fulfillment Smoke","customerEmail":"%s","productCode":"PROD-001","quantity":1}' \
    "$email")
  result=$(curl -sS -H 'Content-Type: application/json' \
    -H "X-Correlation-Id: $correlation_id" \
    -d "$payload" -w $'\n%{http_code}' "$GATEWAY_URL/api/orders" || true)
  ORDER_HTTP=${result##*$'\n'}
  ORDER_BODY=${result%$'\n'*}
}

successful_email="fulfillment-smoke-$(date +%s%N)-$$@example.invalid"
create_order "$successful_email" "fulfillment-smoke-success-$$"
[ "$ORDER_HTTP" = 201 ] \
  || fail "orden gRPC exitosa respondió HTTP $ORDER_HTTP: $ORDER_BODY"
order_status=$(jq -r '.status // empty' <<< "$ORDER_BODY")
order_number=$(jq -r '.orderNumber // empty' <<< "$ORDER_BODY")
[ "$order_status" = CONFIRMED ] \
  || fail "orden gRPC respondió status=$order_status (se esperaba CONFIRMED)"
[ -n "$order_number" ] || fail "la respuesta no contiene orderNumber: $ORDER_BODY"
fulfillment_count=$(psql_in postgres-primary fulfillment_db \
  "SELECT count(*) FROM fulfillments WHERE order_number = '$order_number' AND status = 'READY'")
[ "$fulfillment_count" -eq 1 ] \
  && pass "orden $order_number CONFIRMED y fulfillment READY persistido" \
  || fail "fulfillment_db tiene $fulfillment_count filas READY para $order_number"

docker stop "$FULFILLMENT_CONTAINER" >/dev/null
restart_fulfillment=1
failed_email="fulfillment-outage-$(date +%s%N)-$$@example.invalid"
create_order "$failed_email" "fulfillment-smoke-outage-$$"
[ "$ORDER_HTTP" != 201 ] \
  || fail "el pedido se confirmó con fulfillment detenido: $ORDER_BODY"
failed_order_number=$(psql_in postgres-primary orders_db \
  "SELECT order_number FROM orders WHERE customer_email = '$failed_email'")
[ -n "$failed_order_number" ] \
  || fail "no se persistió el pedido rechazado para $failed_email (HTTP $ORDER_HTTP)"
order_status=$(psql_in postgres-primary orders_db \
  "SELECT status FROM orders WHERE order_number = '$failed_order_number'")
saga_status=$(psql_in postgres-primary orders_db \
  "SELECT status FROM order_sagas WHERE order_number = '$failed_order_number'")
[ "$order_status" = CANCELLED ] && [ "$saga_status" = COMPENSATED ] \
  && pass "fulfillment detenido: order=$order_status saga=$saga_status" \
  || fail "fulfillment detenido dejó order=$order_status saga=$saga_status"
missing_fulfillment=$(psql_in postgres-primary fulfillment_db \
  "SELECT count(*) FROM fulfillments WHERE order_number = '$failed_order_number'")
[ "$missing_fulfillment" -eq 0 ] \
  || fail "se creó una fila fulfillment pese a la caída: $failed_order_number"

docker start "$FULFILLMENT_CONTAINER" >/dev/null
restart_fulfillment=0
for attempt in $(seq 1 60); do
  fulfillment_health=$(docker inspect --format='{{.State.Health.Status}}' "$FULFILLMENT_CONTAINER" 2>/dev/null || true)
  [ "$fulfillment_health" = healthy ] && break
  sleep 2
done
[ "$fulfillment_health" = healthy ] \
  || fail "fulfillment-service no recuperó health SERVING: $fulfillment_health"
pass "fulfillment-service volvió a healthy tras reiniciarse"

recovered_email="fulfillment-recovered-$(date +%s%N)-$$@example.invalid"
create_order "$recovered_email" "fulfillment-smoke-recovered-$$"
[ "$ORDER_HTTP" = 201 ] \
  || fail "orden tras recuperar fulfillment respondió HTTP $ORDER_HTTP: $ORDER_BODY"
order_status=$(jq -r '.status // empty' <<< "$ORDER_BODY")
order_number=$(jq -r '.orderNumber // empty' <<< "$ORDER_BODY")
[ "$order_status" = CONFIRMED ] && [ -n "$order_number" ] \
  || fail "orden tras recuperar fulfillment no quedó CONFIRMED: $ORDER_BODY"
fulfillment_count=$(psql_in postgres-primary fulfillment_db \
  "SELECT count(*) FROM fulfillments WHERE order_number = '$order_number' AND status = 'READY'")
[ "$fulfillment_count" -eq 1 ] \
  && pass "orden $order_number CONFIRMED después de recuperar fulfillment" \
  || fail "fulfillment_db no tiene una fila READY para $order_number"

echo "8) Flujo exitoso de la Saga (P01-saga)"
sh "$(dirname "$0")/../e2e/p01-saga-happy-path.sh"

echo "Smoke test superado."
