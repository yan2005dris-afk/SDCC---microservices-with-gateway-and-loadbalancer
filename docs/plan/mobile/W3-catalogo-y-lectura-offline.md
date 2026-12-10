# W3 · Catálogo, pedidos y lectura offline

**Responsable propuesto:** Allison
**Depende de:** W1
**Desbloquea a:** W4 (pedidos locales)
**Rama sugerida:** `feat/mobile-w3-catalogo-offline`

## Objetivo

Que la app consulte catálogo, pedidos y Saga desde el Gateway y siga funcionando
sin conexión leyendo SQLite, con fecha de última actualización visible
(RF05, RF06, RF07, RF10; Niveles 1 y 2).

## Alcance

### Persistencia local (`lib/data/local/`)

- `ProductDao`, `OrderDao`, `SagaDao` sobre `AppDatabase` (esquema de W1).
- Operaciones transaccionales: `replaceAll`, `upsert`, consultas con `watch`.
- Índices y migración v1 (coordinar con W1).

### Repositorios (`lib/data/repositories/`)

- `ProductRepositoryImpl`: emite primero la caché, refresca del Gateway con
  timeout de 5 s y actualiza `sync_metadata`.
- `OrderRepositoryImpl` (parte de lectura): historial y Saga.
- `SagaRepository`: estado actual y línea de tiempo.
- Estados con `source: remote | cache` y `lastUpdatedAt`.

### Pantallas (`lib/features/`)

- **Catálogo:** búsqueda local, refresco manual, banner offline, «Última
  actualización», estados de carga/vacío/error.
- **Producto:** detalle, stock, precio y «Agregar al carrito».
- **Pedidos:** historial (local + remoto).
- **Pedido/Saga:** detalle y línea de tiempo del estado de la Saga.

## Fuera de alcance

- Crear pedidos y cola offline (W4).
- Login (W2): las pantallas funcionan sin token; el interceptor de W2 es opcional.

## Definition of Done

- [ ] Con backend arriba, catálogo y pedidos vienen del Gateway y se guardan.
- [ ] Con backend abajo, la app muestra la caché y la fecha de la última sync.
- [ ] Un cambio en el servidor (stock o pedido) se refleja al refrescar.
- [ ] Tests de DAOs con `sqflite_common_ffi` y de repositorios con remoto falso.
- [ ] `flutter analyze`/`test` en verde.
- [ ] Evidencias P05 (navegar datos guardados) y P08 (cambio en servidor) en
      `docs/evidencias/mobile/`.
