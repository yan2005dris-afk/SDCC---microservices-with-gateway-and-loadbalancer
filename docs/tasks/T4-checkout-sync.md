# T4 — Carrito, checkout y sincronización

**Rama:** `feat/mobile-t4-checkout-sync`  
**Depende de:** T1 (núcleo + DB), T2 (sesión), T3 (pedidos locales)  
**RF:** RF04 (integración con servicios), RF09 (actualización al reconectar), RF11 (degradación controlada)  
**Pruebas:** P06 (operación sin confirmación remota), P07 (restablecer y actualizar), P09 (backend caído con internet), P10 (restablecer backend)

---

## 1. Carrito — `lib/features/cart/`

### `CartController` (Riverpod)

- [ ] Estado: `List<CartItem>` (productCode, quantity, unitPrice, name)
- [ ] `addItem(Product p, int qty)` — si existe, suma cantidad; si no, agrega
- [ ] `updateQty(String productCode, int qty)` — 0 = eliminar
- [ ] `removeItem(String productCode)`
- [ ] `clear()`
- [ ] Total calculado como getter
- [ ] Persistencia entre reinicios con `SharedPreferences` o tabla SQLite
- [ ] Contador de items en badge del tab de Carrito

### `CartScreen` (`/cart`)

- [ ] Lista de items con nombre, precio unitario, cantidad (stepper +/-), subtotal
- [ ] Total al pie
- [ ] Botón "Eliminar" por item
- [ ] Botón "Proceder al checkout" → navega a `/checkout`
- [ ] Estado vacío: "Tu carrito está vacío"

---

## 2. Checkout — `lib/features/checkout/`

### Lógica de idempotencia

- [ ] Al entrar a `CheckoutScreen` se genera un `Idempotency-Key` (UUID v4)
- [ ] La misma clave se reutiliza en todos los reintentos del mismo intento de compra
- [ ] Solo se genera una nueva clave al entrar de nuevo a la pantalla

### `CheckoutController` (Riverpod)

- [ ] `confirm()`:
  1. Llama `POST /api/orders` con body `{items, userId}` y header `Idempotency-Key`
  2. `201` → confirmado: guarda pedido en SQLite (vía `OrderRepository`), llama `CartController.clear()`
  3. `200` replay → mismo comportamiento que `201`
  4. `400/422` → `RejectedException` con mensaje del servidor → mostrar error, NO vaciar carrito
  5. Timeout/error de red → guarda en `PendingOps` → navegar a pantalla de "pendiente"
- [ ] Nunca mostrar éxito si no hay confirmación del servidor (RF11)

### `CheckoutScreen` (`/checkout`)

- [ ] Resumen del pedido (items, total)
- [ ] Botón "Confirmar pedido" con spinner
- [ ] Tres resultados visualmente distintos:
  - **Confirmado** (verde): "Pedido #ORD-xxx creado. Te notificaremos cuando esté listo."
  - **Rechazado** (rojo): mensaje del servidor, carrito no se vacía
  - **Pendiente** (naranja): "Sin conexión con el servidor. Tu pedido se sincronizará cuando vuelva."

---

## 3. Cola de operaciones pendientes — `lib/data/sync/`

### `PendingOperationDao`

Sobre tabla `PendingOps` del esquema de T1:

- [ ] `insertOp(PendingOperation op)` — `idempotency_key UNIQUE` previene duplicados
- [ ] `getPending()` → `List<PendingOperation>` ordenados por `created_at` FIFO
- [ ] `markSent(String id)`
- [ ] `markFailed(String id, String error)`
- [ ] `delete(String id)`
- [ ] `watchPending()` → `Stream<List<PendingOperation>>`

### `SyncService`

- [ ] Escucha `ConnectivityService.changes`
- [ ] Al pasar a `online` → llama `flush()`
- [ ] `flush()`:
  - Obtiene operaciones pendientes en orden FIFO
  - Para cada una: envía `POST /api/orders` con la **misma** `idempotency_key`
  - `201` o `200` (replay) → `delete(op.id)` — sin duplicar pedido en backend
  - `4xx` definitivo → `markFailed(op.id, msg)` — sin reintento automático
  - Timeout/error de red → `markFailed` temporal + backoff exponencial (2s, 4s, 8s, 16s, 30s max)
  - Solo un flush a la vez (flag booleano o Mutex)
- [ ] `retryOp(String id)` — reintento manual desde la UI

### `SyncScreen` / `SyncWidget`

- [ ] Contador "X operaciones pendientes" en pantalla de Perfil o como banner
- [ ] Lista de operaciones con estado (pendiente/fallida/enviando)
- [ ] Botón "Sincronizar ahora" → llama `SyncService.flush()`
- [ ] Cada fila: descripción del pedido, fecha, estado, error si falló

---

## 4. Pantalla de Perfil — `lib/features/profile/`

- [ ] Nombre y correo del usuario (de `AuthController`)
- [ ] Sección "Operaciones pendientes" (widget de `SyncService`)
- [ ] Botón "Cerrar sesión" → llama `AuthController.logout()` (borra todo — RF12)
- [ ] Versión de la app

---

## 5. `OrderRepository` — parte de escritura

Extiende lo que implementó T3:

- [ ] `createOrder({required List<CartItem> items})` → `CreateOrderResult`
  - Resultado tipado: `OrderConfirmed(order)`, `OrderPending(pendingOp)`, `OrderRejected(msg)`
- [ ] Integrado con `PendingOperationDao` para guardar cuando no hay red

---

## 6. Tests

- [ ] Test de `CartController` (agregar, quitar, persistencia)
- [ ] Test de `CheckoutController` con backend mockeado:
  - `201` → `OrderConfirmed`, carrito vacío
  - Timeout → `OrderPending`, operación en tabla
  - `400` → `OrderRejected`, carrito intacto
- [ ] Test de `SyncService` (doble envío con misma key = un solo pedido en backend)
- [ ] Test de backoff (3 errores de red → `attempts` incrementa, no `4xx`)
- [ ] Test de fallo permanente (`422` → `markFailed`, no reintento)

---

## Definition of Done

- [ ] Con red: checkout crea pedido real y vacía carrito solo con `201`/`200`
- [ ] Sin red: queda como pendiente, UI dice "pendiente" (no "creado")
- [ ] Al reconectar: sync automático, sin pedidos duplicados (idempotencia)
- [ ] Backend caído con internet: error visible, funciones locales siguen
- [ ] `flutter analyze` y `flutter test` en verde
- [ ] Evidencias P06, P07, P09 y P10 en `docs/evidencias/mobile/`

## Archivos propios

```
src/mobile/lib/features/cart/**
src/mobile/lib/features/checkout/**
src/mobile/lib/features/profile/**
src/mobile/lib/data/sync/**
src/mobile/lib/data/local/pending_operation_dao.dart
src/mobile/lib/data/repositories/order_repository_impl.dart  (parte write)
src/mobile/test/features/cart/**
src/mobile/test/features/checkout/**
src/mobile/test/data/sync/**
```

## Endpoints del backend que consume

```
POST /api/orders    {items: [{productCode, quantity}]}
                    Header: Idempotency-Key: <uuid>
                    → 201 {orderNumber, status, ...}
                    → 200 (replay del mismo key)
                    → 400/422 {error: "mensaje"}
```
