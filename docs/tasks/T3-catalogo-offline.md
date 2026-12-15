# T3 — Catálogo y lectura offline

**Rama:** `feat/mobile-t3-catalogo-offline`  
**Depende de:** T1 (AppDatabase, ConnectivityService, repositorios abstractos)  
**RF:** RF05 (persistencia local), RF07 (consulta offline), RF10 (última actualización)  
**Pruebas:** P05 (navegar sin internet), P08 (cambio en servidor → refrescar)

---

## 1. DAOs — `lib/data/local/`

Implementar sobre las tablas que crea T1 (esquema Drift).

### `ProductDao`

- [ ] `watchAll()` → `Stream<List<Product>>`
- [ ] `watchByCode(String code)` → `Stream<Product?>`
- [ ] `replaceAll(List<Product> products)` — transacción: delete + insertAll
- [ ] `search(String query)` — búsqueda local por nombre/código

### `OrderDao`

- [ ] `watchAll()` → `Stream<List<Order>>`
- [ ] `watchByNumber(String orderNumber)` → `Stream<Order?>`
- [ ] `upsert(Order order)` — insert or replace
- [ ] `upsertAll(List<Order> orders)`

### `SagaDao`

- [ ] `watchByOrderNumber(String orderNumber)` → `Stream<Saga?>`
- [ ] `upsert(Saga saga)`

### `SyncMetaDao`

- [ ] `getLastSync(String key)` → `DateTime?`
- [ ] `setLastSync(String key, DateTime at)`

---

## 2. Repositorios — `lib/data/repositories/`

### `ProductRepositoryImpl`

Implementa `ProductRepository` (abstracta de T1).

- [ ] `watchProducts()`:
  1. Emite caché de SQLite inmediatamente (source: `cache`)
  2. Llama `GET /api/inventory/products` con timeout 5 s
  3. Si responde → `replaceAll` en SQLite + actualiza `SyncMeta` (source: `remote`)
  4. Si falla → mantiene caché, emite `ProductsState` con `source: cache` y `lastUpdatedAt` de la DB
- [ ] `refresh()` — fuerza recarga del backend

### `OrderRepositoryImpl` (parte de lectura)

Implementa `OrderRepository` (abstracta de T1) — solo lectura en T3; escritura en T4.

- [ ] `watchOrders()` — igual que catálogo: caché primero, luego remoto
- [ ] `watchOrder(String orderNumber)` — combina `OrderDao` + `SagaDao`
- [ ] `refresh()` — llama `GET /api/orders` y actualiza local

---

## 3. Modelos — `lib/data/models/`

- [ ] `Product(productCode, name, description?, stock, unitPrice)`
- [ ] `Order(orderNumber, status, total, createdAt, syncedAt?)`
- [ ] `OrderItem(orderNumber, productCode, quantity, unitPrice)`
- [ ] `Saga(sagaId, orderNumber, status, updatedAt)`
- [ ] `ProductsState(items, source, lastUpdatedAt?)`
- [ ] `fromJson` / `toJson` para cada modelo

---

## 4. Pantallas — `lib/features/`

### `CatalogScreen` (`/catalog`)

- [ ] Lista de productos con imagen placeholder, nombre, precio y stock
- [ ] `ConnectivityBanner` (widget de T1) cuando no hay red o backend caído
- [ ] Campo de búsqueda local (filtra el stream de SQLite, sin llamar al backend)
- [ ] Pull-to-refresh manual → llama `repository.refresh()`
- [ ] Texto "Última actualización: hace X minutos" (RF10)
- [ ] Estado vacío con mensaje si no hay datos ni en caché

### `ProductDetailScreen` (`/catalog/:code`)

- [ ] Nombre, descripción, precio, stock disponible
- [ ] Botón "Agregar al carrito" (placeholder si T4 no está listo)
- [ ] Muestra si el producto viene de caché

### `OrdersScreen` (`/orders`)

- [ ] Historial de pedidos con estado (badge de color: pendiente/confirmado/fallido)
- [ ] Pull-to-refresh
- [ ] Estado vacío: "No hay pedidos. Haz tu primera compra."

### `OrderDetailScreen` (`/orders/:id`)

- [ ] Datos del pedido: número, total, fecha, items
- [ ] Línea de tiempo del estado de la Saga (stepper visual)
- [ ] Muestra si los datos son de caché

---

## 5. Tests

- [ ] Tests de `ProductDao` y `OrderDao` con `sqflite_common_ffi` (en memoria)
- [ ] Test de `ProductRepositoryImpl` con backend falso (Mockito/mocktail):
  - Backend responde → datos guardados y `source: remote`
  - Backend falla → `source: cache` con `lastUpdatedAt` del DAO
- [ ] Test de búsqueda local (no llama al backend al filtrar)

---

## Definition of Done

- [ ] Con backend arriba: catálogo y pedidos vienen del Gateway y se guardan en SQLite
- [ ] Con backend abajo: la app muestra la caché y la fecha de última sync
- [ ] Un cambio en el servidor se refleja al hacer refresh manual
- [ ] `ConnectivityBanner` aparece cuando corresponde
- [ ] "Última actualización" muestra timestamp real de SQLite
- [ ] `flutter analyze` y `flutter test` en verde
- [ ] Evidencias P05 y P08 en `docs/evidencias/mobile/`

## Archivos propios

```
src/mobile/lib/data/local/product_dao.dart
src/mobile/lib/data/local/order_dao.dart
src/mobile/lib/data/local/saga_dao.dart
src/mobile/lib/data/local/sync_meta_dao.dart
src/mobile/lib/data/models/**
src/mobile/lib/data/repositories/product_repository_impl.dart
src/mobile/lib/data/repositories/order_repository_impl.dart
src/mobile/lib/features/catalog/**
src/mobile/lib/features/orders/**
src/mobile/test/data/**
```

## Endpoints del backend que consume

```
GET /api/inventory/products          → lista de productos con stock
GET /api/inventory/products/{code}   → detalle de producto
GET /api/orders                      → historial de pedidos del usuario
GET /api/orders/{orderNumber}        → detalle + saga
```
