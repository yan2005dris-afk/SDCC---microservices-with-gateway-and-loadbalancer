# Task: Frontend React de la tienda (catálogo, checkout, pedidos y saga)

Slug: frontend-tienda-react
Status: active
Date: 2026-12-09

## Context

Tienda web en React para demostrar el sistema de pedidos de punta a punta:
catálogo desde `inventory-service`, carrito, checkout que crea pedidos reales
vía `api-gateway`, historial de pedidos y visualización del estado de la Saga.
Base visual: plantilla Storefront de HyperUI (HTML + Tailwind) portada a JSX.
Sin autenticación (perfil del proyecto). Despliegue como contenedor nginx en
`compose.yaml`.

## Specs

S1. Compilación limpia: `npm ci`, `npx tsc --noEmit` y `npm run build` pasan.
S2. Catálogo real contra `GET /api/inventory` con paginación, orden, búsqueda y estados de carga/vacío/error.
S3. Detalle de producto contra `GET /api/inventory/{productCode}`; cantidad validada contra stock y botón deshabilitado si no hay stock.
S4. Carrito funcional (Context + `localStorage`): agregar, cambiar cantidad y quitar; persiste tras recargar.
S5. Checkout real: un `POST /api/orders` por línea del carrito con `Idempotency-Key`; muestra el resultado del backend y limpia el carrito solo si todo se creó.
S6. Historial de pedidos (`GET /api/orders`) y detalle (`GET /api/orders/{id}`).
S7. Vista de Saga (`GET /api/orders/{orderNumber}/saga`) con refresco hasta estado terminal y visualización de estado, paso actual y motivo de fallo.
S8. Contenedor nginx en Compose que sirve la SPA y enruta `/api` al gateway sin CORS; flujo e2e verificado contra el stack real.

## Tasks

- [ ] T1: Scaffold de `src/frontend/` (Vite + React + TypeScript + Tailwind v4 + react-router).
- [ ] T2: Capa de API tipada y tipos de dominio compartidos con los DTO del backend.
- [ ] T3: Componentes de layout y catálogo portados de HyperUI (header, footer, tarjetas con placeholder, filtros, paginación).
- [ ] T4: Carrito, checkout y confirmación.
- [ ] T5: Historial de pedidos, detalle y vista de Saga con polling.
- [ ] T6: `Dockerfile` multi-stage, `nginx.conf`, servicio `frontend` en `compose.yaml` y verificación e2e.

## Log

- L1: Task scaffolded for slug "frontend-tienda-react": Frontend React de la tienda (catálogo, checkout, pedidos y saga).
- L2: Specs S1..S8 y tareas T1..T6 definidas con el humano (plantilla HyperUI, placeholders de imagen, historial incluido, nginx como contenedor).
- L3: Implementación completa en `src/frontend/` (React + Vite + Tailwind v4 + react-router), servicio `frontend` en `compose.yaml` y evidencia S1..S8 verificada contra el stack real (build, DOM, HTTP e2e y flujo UI con Playwright).
