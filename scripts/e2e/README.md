# Evidencias P11–P15 (adenda técnica)

Scripts que reproducen las pruebas de la adenda contra el stack real y dejan
log y capturas en `docs/evidencias/`.

## Prerrequisitos

- Stack completo levantado y saludable:
  `docker compose up -d --build --wait --wait-timeout 600`
- Node 20+ y, una sola vez, `npm install` en esta carpeta (instala Playwright).
- Navegador de Playwright: `npx playwright install chromium` (si no está ya).
- Docker CLI para P13–P15 (detienen servicios y consultan PostgreSQL).
- Frontend en `http://localhost:3000` y Gateway en `http://localhost:8080`
  (configurables con `FRONTEND_URL` y `GATEWAY_URL`).

## Ejecución

```bash
cd scripts/e2e
npm install
npm run p11   # proceso iniciado desde la UI + efectos reales
npm run p12   # transiciones automáticas por SSE
npm run p13   # 3 solicitudes concurrentes sobre stock limitado
npm run p14   # corte y reconexión del frontend (replay Last-Event-ID)
npm run p15   # caída de payment-service, compensación y recuperación
npm run all   # las cinco en orden
```

Cada script termina con exit code 0 solo si todas sus aserciones se cumplen y
escribe su evidencia:

| Script | Evidencia |
|---|---|
| `p11-ui-create-order.mjs` | `docs/evidencias/P11-ui-create-order.log` + capturas |
| `p12-sse-live-updates.mjs` | `docs/evidencias/P12-sse-live-updates.log` |
| `p13-concurrent-stock.mjs` | `docs/evidencias/P13-concurrency-stock.log` |
| `p14-sse-reconnect.mjs` | `docs/evidencias/P14-sse-reconnect.log` + captura |
| `p15-service-outage.mjs` | `docs/evidencias/P15-payment-outage.log` + capturas |

## Notas

- P13 modifica temporalmente el stock del producto de prueba y lo restaura al
  final (aunque falle, el bloque `finally` lo restaura).
- P15 detiene `payment-service` y lo reinicia en el `finally`; no toca otros
  servicios.
- P14 detiene el contenedor `frontend` unos segundos y lo vuelve a arrancar.
- Los scripts asumen la topología de `compose.yaml` (contenedores
  `postgres-primary`, `payment-service`, `frontend`). Con otros nombres hay
  que ajustar los comandos `docker`.
