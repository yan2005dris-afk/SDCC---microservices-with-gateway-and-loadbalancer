#!/usr/bin/env sh
set -eu

repo_root="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
docker run --rm \
  --security-opt label=disable \
  --user "$(id -u):$(id -g)" \
  -v "$repo_root:/workspace" \
  -w /workspace/docs/api-contracts/proto \
  namely/protoc-all:1.51_0 \
  -f fulfillment.proto \
  -l go \
  -o /workspace/src/fulfillment-service/proto/v1 \
  --go-source-relative