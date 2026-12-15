# Beyond the Browser — Task Board

**Tecnología:** Flutter (Dart) · Android APK obligatoria  
**Reto:** Ruta A — offline-first sobre los microservicios existentes  
**Branch base:** `feat/beyond-the-browser-flutter`

## Tareas

| Tarea | Archivo | Depende de | RF cubiertos | Pruebas |
|---|---|---|---|---|
| T1 — Núcleo e infraestructura | [T1-nucleo-ci.md](T1-nucleo-ci.md) | — (ruta crítica) | RF01, RF06, RF08 | P01, P04 |
| T2 — Auth service + sesión | [T2-auth-service.md](T2-auth-service.md) | T1 (scaffold) | RF03, RF12 | P02, P03 |
| T3 — Catálogo y lectura offline | [T3-catalogo-offline.md](T3-catalogo-offline.md) | T1 | RF05, RF07, RF10 | P05, P08 |
| T4 — Carrito, checkout y sync | [T4-checkout-sync.md](T4-checkout-sync.md) | T1 + T2 + T3 | RF04, RF09, RF11 | P06, P07, P09, P10 |
| T5 — Docs, video y entrega | [T5-todos.md](T5-todos.md) | T1–T4 | — | P01–P10 (grabación) |

## Arquitectura existente del backend

```
API Gateway (8080)   ← móvil apunta aquí
├── order-service    Java / Spring Boot  → RabbitMQ → inventory-service
├── payment-service  Python
├── fulfillment-service  Go / gRPC
├── inventory-service  Java
└── auth-service     Java / Spring Boot  (NUEVO — crea Gino)
Eureka (8761)
RabbitMQ (5672 / 15672)
```

Emulador Android → `10.0.2.2:8080`  
Dispositivo físico → IP de la LAN

## Contratos compartidos (congelar Día 1)

Viven en `src/mobile/lib/core/` y `src/mobile/lib/data/`.  
Cualquier cambio avisa al equipo antes de mergear.

```dart
// Excepciones
sealed class AppException …
  NetworkException, ServerException, UnauthorizedException, RejectedException

// Conectividad
enum ConnectionStatus { online, offlineDevice, backendUnavailable }

// Repositorios (interfaces)
abstract class ProductRepository { Stream<ProductsState> watchProducts(); Future<void> refresh(); }
abstract class OrderRepository   { Stream<List<Order>> watchOrders(); … }
```

## Hitos

| Día | Hito |
|---|---|
| 1 | Contratos congelados, scaffold en `src/mobile/`, `auth-service` iniciado |
| 2 | APK debug en CI, login funcional contra backend |
| 3 | Catálogo con SQLite + carrito |
| 4 | Pedidos/Saga offline + checkout online |
| 5 | Sync + perfil + integración completa |
| 6 | Pruebas P01–P10 + correcciones |
| 7 | README, PDF, GitHub Release, video |

## Reglas de equipo

- Rama por persona: `feat/mobile-t1-core`, `feat/mobile-t2-auth`, etc.
- PR destino: `feat/beyond-the-browser-flutter`
- Todo PR entra con `flutter analyze` y `flutter test` en verde
- `core/` y esquema SQLite: solo los tocan T1 y T3 de mutuo acuerdo
- Sin secretos en el repo: usar `.env.example` con valores ficticios
- Sincronización diaria 15 min: contratos, bloqueos, estado APK
