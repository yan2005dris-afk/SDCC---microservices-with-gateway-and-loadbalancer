#!/usr/bin/env sh
# Verifica que .env.example documente todas las variables usadas en compose.yaml
# y que ningún valor tipo PASSWORD parezca una credencial real.
set -eu

compose="${COMPOSE_FILE:-compose.yaml}"
envfile="${ENV_FILE:-.env.example}"

[ -f "$compose" ] || { echo "missing $compose" >&2; exit 1; }
[ -f "$envfile" ] || { echo "missing $envfile" >&2; exit 1; }

status=0

# 1) Cada ${VAR usada en compose debe estar documentada en .env.example
keys=$(grep -o '\${[A-Z0-9_]*' "$compose" | sed 's/^\${//' | sort -u)
for key in $keys; do
  if ! grep -qE "^[[:space:]]*#?[[:space:]]*${key}=" "$envfile"; then
    echo "missing ${key} in ${envfile}" >&2
    status=1
  fi
done

# 2) Valores tipo *PASSWORD* no deben parecer credenciales reales
if grep -Ei '^[[:space:]]*[A-Z0-9_]*PASSWORD[[:space:]]*=' "$envfile" | grep -vqiE 'demo|change_me'; then
  echo "password-like value without demo/change_me in ${envfile}" >&2
  status=1
fi

if [ "$status" -eq 0 ]; then
  echo "env example OK"
else
  exit 1
fi
