# Plan: Frontend React de la tienda (catálogo, checkout, pedidos y saga)

Status: review

## 1. Descripción y alcance

Tienda web para demostrar el sistema de pedidos completo desde el navegador:
catálogo de productos desde `inventory-service`, carrito, checkout que crea
pedidos reales vía `api-gateway`, historial de pedidos y vista del estado de la
Saga con refresco en vivo. La base visual es la plantilla Storefront de HyperUI
(HTML + Tailwind), portada a componentes JSX reutilizables.

Fuera de alcance: autenticación, pasarela de pago real, imágenes de producto
(se usan placeholders), dark mode (se mantiene la estructura lista pero no es
criterio de aceptación).

Tamaño estimado: L (frontend nuevo completo).
Estrategia de entrega: Single Pull Request a `develop`.

## 2. Dependencias previas

- `api-gateway` con rutas `/api/orders/**` y `/api/inventory/**` (ya existen).
- Stack levantado con `docker compose up` (PostgreSQL, RabbitMQ, Eureka, servicios).

## 3. Specs numeradas

- **S1**: `npm ci`, `npx tsc --noEmit` y `npm run build` terminan sin errores.
- **S2**: El catálogo (`/`) consume `GET /api/inventory?page&size&sort` y muestra
  tarjetas con nombre, descripción, precio y stock; incluye búsqueda por nombre,
  orden (nombre/precio/stock), paginación y estados de carga (skeleton), vacío y
  error con reintento.
- **S3**: El detalle (`/producto/:productCode`) consume
  `GET /api/inventory/{productCode}`; valida la cantidad contra el stock, muestra
  el badge de agotado y deshabilita la compra si `stock = 0`.
- **S4**: El carrito (`/carrito`) usa Context + `localStorage`: agregar, cambiar
  cantidad y quitar líneas; sobrevive a un refresh del navegador.
- **S5**: El checkout (`/checkout`) envía un `POST /api/orders` por cada línea del
  carrito con `Idempotency-Key` (UUID estable por intento) y el cuerpo
  `{customerName, customerEmail, productCode, quantity}`; muestra 201 (creado),
  200 (reintento idempotente) y errores del backend con su mensaje; solo limpia el
  carrito si todas las líneas se crearon.
- **S6**: El historial (`/pedidos`) consume `GET /api/orders` y el detalle
  (`/pedidos/:id`) consume `GET /api/orders/{id}`, mostrando número, cliente,
  total, estado, fecha e items.
- **S7**: La vista de Saga del pedido consume
  `GET /api/orders/{orderNumber}/saga` con refresco automático cada 3 s hasta
  `terminal = true`, y muestra `status`, `currentStep`, `failureReason` y
  `updatedAt` como timeline.
- **S8**: El contenedor `frontend` (nginx) sirve la SPA con fallback a
  `index.html` y hace proxy de `/api` a `api-gateway:8080` (mismo origen, sin CORS);
  el flujo catálogo → carrito → checkout → historial → saga se verifica contra el
  stack real.

## 4. Contrato de entrada

APIs existentes del backend (consumidas vía gateway):

| Uso | Endpoint |
|---|---|
| Catálogo | `GET /api/inventory?page=0&size=12&sort=name,asc` |
| Producto | `GET /api/inventory/{productCode}` |
| Crear pedido | `POST /api/orders` + `Idempotency-Key` |
| Historial | `GET /api/orders` |
| Pedido | `GET /api/orders/{id}` (opcional `X-Consistency: critical`) |
| Saga | `GET /api/orders/{orderNumber}/saga` |

Formas JSON:

- `PagedResponse<ProductResponse>`:
  `{content: [{productCode, name, description, stock, unitPrice}], totalElements, totalPages, currentPage, size}`
- `CreateOrderRequest`: `{customerName?, customerEmail?, productCode, quantity}`
- `OrderResponse`: `{id, orderNumber, customerName, customerEmail, totalAmount, status, createdAt, items:[...]}`
- `OrderSagaResponse`: `{orderNumber, status, currentStep, correlationId, failureReason, terminal, createdAt, updatedAt}`

## 5. Contrato de salida

- Carpeta `src/frontend/` nueva con la SPA y su imagen Docker.
- Servicio `frontend` añadido a `compose.yaml`:

  ```yaml
  frontend:
    build: ./frontend
    container_name: frontend
    ports:
      - "${FRONTEND_PORT:-3000}:80"
    depends_on:
      - api-gateway
    networks:
      - sdcc-network
  ```

- App disponible en `http://localhost:3000` con las rutas `/`, `/producto/:code`,
  `/carrito`, `/checkout`, `/pedidos`, `/pedidos/:id` y 404.
- `video-demo/` y los servicios backend no se modifican.

## 6. Seguridad y resiliencia

- Sin autenticación (perfil del proyecto); no se manejan secretos en el frontend.
- El `Idempotency-Key` evita pedidos duplicados ante doble clic o reintento.
- Errores del backend se muestran con su mensaje (`4xx`) y los fallos de red con
  reintento; el catálogo y las listas tienen estado de error explícito.
- El proxy nginx evita CORS y expone solo `/api`; no se publica nada más del
  gateway.
- Contenedor nginx sin privilegios adicionales; build de producción sin
  `node_modules` dentro de la imagen final.

## 7. Archivos afectados

- `src/frontend/` (nuevo): `package.json`, `vite.config.ts`, `tsconfig.json`,
  `index.html`, `Dockerfile`, `nginx.conf`, `.gitignore`, `README.md` y `src/`
  (`main.tsx`, `App.tsx`, `types.ts`, `api/client.ts`,
  `context/CartContext.tsx`, `components/*`, `pages/*`).
- `compose.yaml`: servicio `frontend`.
- `README.md`: mención del frontend y cómo levantarlo (sección breve).

## 8. Evidencia de verificación

Verificación local (2026-12-09) con el stack real de Compose, remapeando en el host los
puertos de los servicios porque otro proyecto ocupaba 8080–8083 (override temporal fuera
del repo: `api-gateway` 18080, frontend 13000; los nombres internos no cambian).

- **S1** — estado: cumplido. `npm run build` (tsc -b + vite build) exit 0; bundle
  305.66 kB JS (92.79 kB gzip) y 28.38 kB CSS.
- **S2** — estado: cumplido. `GET /api/inventory` vía nginx devuelve los 5 productos de
  la semilla y el DOM renderiza 5 tarjetas con búsqueda, orden, filtros, paginación y
  estados de carga/vacío/error.
- **S3** — estado: cumplido. `/producto/PROD-001` muestra nombre, descripción, precio,
  «En stock: 47», stepper limitado al stock y botón de compra; agotado se deshabilita.
- **S4** — estado: cumplido. Agregado desde el detalle y visible en `/carrito` tras una
  navegación completa (persistencia en `localStorage`), con cambio de cantidad y borrado.
- **S5** — estado: cumplido. El checkout de la UI creó `ORD-889FD283C436DF49D9272CEC`
  y el historial lo muestra con el cliente `E2E UI`; el reintento con la misma
  `Idempotency-Key` por HTTP devolvió `200` con el mismo pedido (sin duplicar).
- **S6** — estado: cumplido. `/pedidos` lista los pedidos reales y `/pedidos/4` muestra
  cabecera, items y total de `ORD-4D4BDD47DD184722F2BD805E`.
- **S7** — estado: cumplido. La vista de Saga muestra `COMPLETED` terminal, paso actual,
  correlación y `updatedAt`; deja de refrescar al llegar a estado terminal y se puede
  refrescar a mano. Cabeceras reales visibles: `BD: REPLICA_1`, `Instancia:
  order-service-1:8081`, `Lag réplica: 0 ms`.
- **S8** — estado: cumplido. Contenedor `frontend` (nginx) sirviendo la SPA en `:3000`
  (`/pedidos` responde 200 text/html por el fallback), `/api` proxificado al gateway y
  flujo e2e por navegador real (Playwright): producto → carrito → checkout → historial →
  saga.

## Notas

- Stack: React 19 + Vite + TypeScript + Tailwind CSS v4 (`@tailwindcss/vite`) +
  `react-router-dom`. Carrito con Context y `localStorage` (sin librería extra).
- Los productos no tienen imágenes: placeholder con bloque de color, iniciales
  y un icono SVG.
- El checkout crea una orden por línea del carrito porque `POST /api/orders`
  acepta un solo `productCode` + `quantity` por pedido; se informa el resultado
  de cada orden.
- En desarrollo: `npm run dev` con proxy de Vite `/api → http://localhost:8080`.
- El HTML de HyperUI se adapta a JSX componente a componente; las clases Tailwind
  se conservan.
