# Plan móvil Flutter · índice de delegación

Reto **Beyond the Browser** (APK Android, offline-first). Este directorio separa el
plan en paquetes funcionales para repartirlos entre 4 personas.

- Plan maestro (PDD): `pdd/plan/beyond-the-browser-flutter.md`
- Especificación y tareas: `pdd/tasks/beyond-the-browser-flutter.md`
- Este índice: contratos compartidos, dependencias, hitos y reglas.

## Paquetes

| Plan | Archivo | Responsable propuesto | Depende de | Desbloquea |
|---|---|---|---|---|
| W1 | [Núcleo, infraestructura y CI](W1-nucleo-e-infraestructura.md) | Yandris | — | W2, W3, W4 |
| W2 | [Autenticación y sesión](W2-autenticacion-y-sesion.md) | Gino | W1 (app) | W4 (checkout con sesión) |
| W3 | [Catálogo y lectura offline](W3-catalogo-y-lectura-offline.md) | Allison | W1 | W4 (pedidos locales) |
| W4 | [Carrito, checkout y sincronización](W4-carrito-checkout-y-sync.md) | Andy | W1, W2, W3 | — |
| W5 | [Documentación y video](W5-documentacion-y-video.md) | Todos | W1–W4 | Entrega |

Los nombres son una propuesta: se pueden intercambiar sin cambiar el contenido.

## Contratos compartidos (congelar el día 1)

Estos tipos viven en `src/mobile/lib/` y cualquier cambio se avisa al equipo.

```dart
// core/config/app_config.dart
class AppConfig {
  // Emulador Android: 10.0.2.2 apunta al host. Dispositivo físico: IP de la LAN.
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );
}

// core/error/app_exception.dart
sealed class AppException implements Exception {
  final String message;
  const AppException(this.message);
}
class NetworkException extends AppException { ... }   // sin red / timeout
class ServerException extends AppException { ... }    // 5xx
class UnauthorizedException extends AppException { ... } // 401
class RejectedException extends AppException { ... }  // 4xx de negocio

// core/storage/token_store.dart
abstract class TokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> clear();
}

// core/connectivity/connection_status.dart
enum ConnectionStatus { online, offlineDevice, backendUnavailable }

abstract class ConnectivityService {
  ConnectionStatus get current;
  Stream<ConnectionStatus> get changes;
  Future<ConnectionStatus> checkNow();
}

// data/models/product.dart  (Order, OrderItem y Saga siguen el mismo patrón)
class Product {
  final String productCode, name;
  final String? description;
  final int stock;
  final double unitPrice;
  const Product({...});
  factory Product.fromJson(Map<String, dynamic> json) => ...;
}

// data/repositories/product_repository.dart
abstract class ProductRepository {
  Stream<ProductsState> watchProducts();
  Future<void> refresh();
}

// data/repositories/order_repository.dart
sealed class CreateOrderResult {}
class OrderConfirmed extends CreateOrderResult { final Order order; }
class OrderPending extends CreateOrderResult { final PendingOperation operation; }
class OrderRejected extends CreateOrderResult { final String message; }

abstract class OrderRepository {
  Stream<List<Order>> watchOrders();
  Future<CreateOrderResult> createOrder({required String productCode, required int quantity});
  Future<void> refresh();
}
```

`ProductsState` incluye `items`, `source` (`remote`/`cache`) y `lastUpdatedAt`.

## Rutas de navegación (go_router)

```text
/login
/                      shell con tabs
  /catalog             tab 1
  /orders              tab 2
  /profile             tab 3
/catalog/:productCode
/cart
/checkout
/orders/:orderNumber
```

## Hitos

| Día | Hito | Dueño |
|---|---|---|
| 1 | Contratos congelados + scaffold + `auth-service` backend | Todos / W1 / W2 |
| 2 | APK en CI + servicios del núcleo + login UI | W1 / W2 |
| 3 | Catálogo con SQLite + carrito | W3 / W4 |
| 4 | Pedidos/Saga offline + checkout online | W3 / W4 |
| 5 | Sincronización + perfil + integración | W4 / W2 / W1 |
| 6 | Pruebas P01–P10 y correcciones | Todos |
| 7 | README, PDF, Release y video | W5 |

## Reglas

- Rama por persona (`feat/mobile-w1-core`, etc.) → PR a `feat/beyond-the-browser-flutter`.
- `core/` y el esquema SQLite solo los tocan sus dueños (W1 y W3) de mutuo acuerdo.
- Cada PR entra con `flutter analyze` y `flutter test` en verde.
- Sincronización diaria de 15 minutos: contratos, bloqueos y estado de la APK.
- Sin secretos en el repositorio: `.env.example` con valores ficticios.
