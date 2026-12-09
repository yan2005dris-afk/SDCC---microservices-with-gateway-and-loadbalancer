#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CANONICAL="${ROOT_DIR}/docs/api-contracts/proto/fulfillment.proto"
GO_SOURCE="${ROOT_DIR}/src/proto/fulfillment.proto"
JAVA_SOURCE="${ROOT_DIR}/src/order-service/src/main/proto/fulfillment.proto"

for generation_source in "${GO_SOURCE}" "${JAVA_SOURCE}"; do
  if ! cmp -s "${CANONICAL}" "${generation_source}"; then
    echo "[FAIL] ${generation_source} differs from canonical ${CANONICAL}" >&2
    exit 1
  fi
done

sha256sum "${CANONICAL}" "${GO_SOURCE}" "${JAVA_SOURCE}"
echo "[OK] generated Go/Java sources match canonical fulfillment.proto"