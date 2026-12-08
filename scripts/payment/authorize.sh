#!/usr/bin/env bash
# Authorizes a simulated payment (200 AUTHORIZED).
set -euo pipefail

BASE_URL="${PAYMENT_BASE_URL:-http://localhost:8084}"
ORDER_NUMBER="${1:-ORD-demo-$(date +%s)}"

curl -sS -i -X POST "${BASE_URL}/api/payments" \
  -H 'Content-Type: application/json' \
  -H "X-Correlation-Id: cid-${ORDER_NUMBER}" \
  -H "Idempotency-Key: ${ORDER_NUMBER}" \
  -d "{\"orderNumber\":\"${ORDER_NUMBER}\",\"customerEmail\":\"demo@example.invalid\",\"amount\":3799.98,\"currency\":\"USD\",\"simulateOutcome\":\"AUTHORIZE\"}"
