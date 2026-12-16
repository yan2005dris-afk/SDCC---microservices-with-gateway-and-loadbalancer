# SDCC Store · Frontend

Tienda de demostración en React para el sistema de pedidos distribuido.
Consume el backend a través de `api-gateway` bajo `/api`:

| Pantalla | Ruta | Endpoint |
|---|---|---|
| Catálogo | `/` | `GET /api/inventory` |
| Producto | `/producto/:productCode` | `GET /api/inventory/{productCode}` |
| Carrito | `/carrito` | — (localStorage) |
| Checkout | `/checkout` | `POST /api/orders` |
| Pedidos | `/pedidos` | `GET /api/orders` |
| Detalle + Saga | `/pedidos/:id` | `GET /api/orders/{id}` · `GET /api/orders/{orderNumber}/saga` |

## Desarrollo

```bash
npm install
npm run dev   # http://localhost:5173 con proxy /api → http://localhost:8080
```

Requiere el `api-gateway` corriendo en `localhost:8080` (o `docker compose up`).

## Producción (contenedor)

```bash
docker compose up -d --build frontend
# http://localhost:3000
```

nginx sirve el build de Vite y reenvía `/api` a `api-gateway:8080` dentro de la
red de Compose (sin CORS). La configuración está en `nginx.conf`.

## Estructura

```
src/
├── api/client.ts          # Cliente tipado del backend
├── components/            # Layout, tarjetas, saga, estados
├── context/CartContext.tsx # Carrito persistido en localStorage
├── lib/format.ts          # Moneda, fechas, idempotencia
├── pages/                 # Catálogo, producto, carrito, checkout, pedidos
└── types.ts               # Tipos compartidos con los DTO del backend
```

La base visual adapta la plantilla *Storefront* de
[HyperUI](https://www.hyperui.dev/) (HTML + Tailwind) a componentes JSX.
