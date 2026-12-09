#!/usr/bin/env bash
# Serves the interactive slides at http://localhost:4100
set -euo pipefail

port="${SLIDES_PORT:-4100}"
root="$(CDPATH= cd -- "$(dirname -- "$0")/../../docs/video/slides" && pwd)"

echo "Slides en http://localhost:${port}  (Ctrl+C para detener)"
exec python3 -m http.server "$port" --bind 127.0.0.1 --directory "$root"
