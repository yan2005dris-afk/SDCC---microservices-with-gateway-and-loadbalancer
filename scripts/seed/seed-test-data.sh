#!/usr/bin/env bash
# =============================================================================
# Datos de prueba para la app y la API: usuarios, productos y pedidos.
#
# Uso (desde la raíz del repo, en el servidor):
#   ./scripts/seed/seed-test-data.sh
#
# - Pide una contraseña (no se guarda en ningún archivo) y la asigna a todos los
#   usuarios de prueba. El hash BCrypt lo genera PostgreSQL con pgcrypto y es
#   compatible con el BCryptPasswordEncoder de auth-service.
# - El sistema no tiene roles: el perfil va en el nombre visible del usuario.
# - Los pedidos se crean por la API (POST /api/orders) para que recorran la saga
#   real (reserva de stock, pago y fulfillment). Llevan Idempotency-Key, así que
#   ejecutar el script otra vez no los duplica.
# - Es idempotente: volver a ejecutarlo actualiza la contraseña de los usuarios
#   de prueba y no duplica productos ni pedidos.
#
# Variables opcionales:
#   TEST_USERS_PASSWORD  contraseña sin preguntar (mínimo 8 caracteres)
#   COMPOSE_FILES        por defecto "-f compose.yaml -f compose.prod.yaml"
#   API_URL              por defecto http://127.0.0.1:8080
# =============================================================================
set -euo pipefail

cd "$(dirname "$0")/../.."

COMPOSE_FILES="${COMPOSE_FILES:--f compose.yaml -f compose.prod.yaml}"
API_URL="${API_URL:-http://127.0.0.1:8080}"
# shellcheck disable=SC2086
compose() { docker compose $COMPOSE_FILES "$@"; }

PGUSER_NAME="$(grep -E '^POSTGRES_USER=' .env 2>/dev/null | cut -d= -f2- || true)"
PGUSER_NAME="${PGUSER_NAME:-admin}"

PW="${TEST_USERS_PASSWORD:-}"
if [ -z "$PW" ]; then
  read -r -s -p "Contraseña para los usuarios de prueba (mín. 8 caracteres): " PW
  echo
  read -r -s -p "Repítela: " PW2
  echo
  [ "$PW" = "$PW2" ] || { echo "Las contraseñas no coinciden." >&2; exit 1; }
fi
[ "${#PW}" -ge 8 ] || { echo "La contraseña debe tener al menos 8 caracteres." >&2; exit 1; }

echo "==> 1/3 Usuarios de prueba (auth_db)"
compose exec -T -e SEED_PW="$PW" postgres-primary sh -c \
  'psql -U "$0" -d auth_db -v ON_ERROR_STOP=1 -q -v pw="$SEED_PW"' "$PGUSER_NAME" <<'SQL'
CREATE EXTENSION IF NOT EXISTS pgcrypto;
INSERT INTO users (email, password_hash, display_name)
SELECT u.email, crypt(:'pw', gen_salt('bf', 10)), u.display_name
FROM (VALUES
  ('admin@sdcc.local',         'Administrador SDCC (Admin)'),
  ('operador@sdcc.local',      'Carlos Vera (Operador de bodega)'),
  ('soporte@sdcc.local',       'María León (Soporte)'),
  ('cliente.ana@sdcc.local',   'Ana Torres (Cliente)'),
  ('cliente.luis@sdcc.local',  'Luis Mena (Cliente frecuente)'),
  ('cliente.sofia@sdcc.local', 'Sofía Ríos (Cliente nuevo)')
) AS u(email, display_name)
ON CONFLICT (email) DO UPDATE
  SET password_hash = EXCLUDED.password_hash,
      display_name  = EXCLUDED.display_name;
SELECT email, display_name FROM users ORDER BY id;
SQL

echo "==> 2/3 Productos adicionales (inventory_db)"
compose exec -T postgres-primary sh -c \
  'psql -U "$0" -d inventory_db -v ON_ERROR_STOP=1 -q' "$PGUSER_NAME" <<'SQL'
INSERT INTO inventory_products (product_code, name, description, stock, reserved_stock, unit_price, version)
VALUES
('PROD-006', 'Webcam Full HD 1080p', 'Micrófono estéreo y corrección de luz', 60, 0, 49.90, 0),
('PROD-007', 'Disco SSD Externo 1TB', 'USB-C 3.2, lectura 1050 MB/s', 45, 0, 119.00, 0),
('PROD-008', 'Hub USB-C 7 en 1', 'HDMI 4K, USB 3.0, lector SD, carga 100W', 80, 0, 39.99, 0),
('PROD-009', 'Silla Ergonómica', 'Soporte lumbar ajustable y malla transpirable', 15, 0, 289.00, 0),
('PROD-010', 'Tablet 11 pulgadas', '128GB, pantalla 120Hz', 25, 0, 349.99, 0),
('PROD-011', 'Router Wi-Fi 6', 'Doble banda AX3000', 35, 0, 129.50, 0),
('PROD-012', 'Parlante Bluetooth', 'Resistente al agua IP67, 20 h de batería', 3, 0, 79.00, 0)
ON CONFLICT (product_code) DO NOTHING;
SELECT product_code, name, stock FROM inventory_products ORDER BY product_code;
SQL

echo "==> 3/3 Pedidos de ejemplo por la API ($API_URL)"
# nombre|email|producto|cantidad|clave de idempotencia
ORDERS=(
  "Ana Torres|cliente.ana@sdcc.local|PROD-001|1|seed-order-001"
  "Ana Torres|cliente.ana@sdcc.local|PROD-004|2|seed-order-002"
  "Luis Mena|cliente.luis@sdcc.local|PROD-003|1|seed-order-003"
  "Luis Mena|cliente.luis@sdcc.local|PROD-007|1|seed-order-004"
  "Luis Mena|cliente.luis@sdcc.local|PROD-008|3|seed-order-005"
  "Sofía Ríos|cliente.sofia@sdcc.local|PROD-005|1|seed-order-006"
  "Sofía Ríos|cliente.sofia@sdcc.local|PROD-012|10|seed-order-007"
)
for o in "${ORDERS[@]}"; do
  IFS='|' read -r name email code qty key <<<"$o"
  body=$(printf '{"customerName":"%s","customerEmail":"%s","productCode":"%s","quantity":%s}' \
    "$name" "$email" "$code" "$qty")
  status=$(curl -sS -o /tmp/seed-order.json -w '%{http_code}' -X POST "$API_URL/api/orders" \
    -H 'Content-Type: application/json' -H "Idempotency-Key: $key" -d "$body" || true)
  printf '  %-14s %-26s %s x%-3s -> HTTP %s\n' "$key" "$email" "$code" "$qty" "$status"
done
rm -f /tmp/seed-order.json
echo
echo "Listo. Esperado: HTTP 201 (o 200 si el pedido ya existía de una ejecución anterior)."
echo "seed-order-007 pide 10 unidades de PROD-012 (stock 3): debe ser rechazado por falta"
echo "de stock (HTTP 4xx), para probar ese caso en la app."
