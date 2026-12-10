# W4 · Carrito, checkout y sincronización

**Responsable propuesto:** Andy
**Depende de:** W1 (núcleo), W2 (sesión), W3 (pedidos locales)
**Desbloquea a:** cierre de la funcionalidad offline (Nivel 3)
**Rama sugerida:** `feat/mobile-w4-checkout-sync`

## Objetivo

Completar la compra sin falsos éxitos y permitir diferirla sin conexión,
sincronizándola al reconectar con idempotencia (RF04, RF09, RF11; Nivel 3).

## Alcance

### Carrito (`lib/features/cart/`)

- `CartController` (Riverpod): agregar, cambiar cantidad, quitar, total.
- Persistencia del carrito entre reinicios (SQLite o `shared_preferences`).
- `CartScreen` y badge de artículos en la tab bar.

### Checkout (`lib/features/checkout/`)

- Al entrar se genera un `Idempotency-Key` (UUID v4) y se conserva durante todo el intento.
- `POST /api/orders` con los datos del usuario de la sesión.
- Resultado tipado (`CreateOrderResult`):
  - `201` → confirmado: guardar pedido local y vaciar carrito.
  - `200` (replay del backend) → confirmado con el mismo pedido.
  - `400/422` → rechazo definitivo con mensaje del servidor.
  - timeout / error de red → **pendiente** en `pending_operations` (nunca éxito).
- `CheckoutScreen` muestra los tres resultados de forma inequívoca.

### Cola y sincronización (`lib/data/sync/`)

- `PendingOperationDao` (tabla de W1): `payload`, `idempotency_key UNIQUE`,
  `attempts`, `last_error`, `created_at`.
- `SyncService`:
  - Escucha `ConnectivityService`; al pasar a `online` vacía la cola en orden FIFO.
  - Reintenta con la **misma** clave: si el primer envío sí llegó, el backend
    responde `200` y se elimina la pendiente sin duplicar.
  - Error de red/timeout → se conserva y se reintenta con backoff (2, 4, 8… 30 s).
  - `4xx` definitivo → se marca como fallida con mensaje, sin reintento automático.
  - Un único flush a la vez (flag/mutex).
- UI: contador de pendientes, estado de cada una y botón «Sincronizar ahora».

## Fuera de alcance

- Resolución de conflictos más allá de la idempotencia del backend.
- Notificaciones push.

## Definition of Done

- [ ] Con red: el checkout crea el pedido real y el carrito se vacía solo con confirmación.
- [ ] Sin red: queda como pendiente y la UI no dice «creado».
- [ ] Al reconectar: una sola sincronización, sin pedidos duplicados.
- [ ] Backend caído (con internet): se muestra el error remoto y la parte local sigue.
- [ ] Tests de la cola (doble envío = un pedido), backoff y fallo permanente.
- [ ] `flutter analyze`/`test` en verde.
- [ ] Evidencias P06, P07, P09 y P10 en `docs/evidencias/mobile/`.
