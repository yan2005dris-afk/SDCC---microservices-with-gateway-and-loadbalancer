import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';

/// Resultado tipado de [OrderRepository.createOrder].
///
/// Nunca se reporta éxito si el pedido no fue confirmado por el backend.
sealed class CreateOrderResult {
  const CreateOrderResult();
}

/// El backend confirmó el pedido (`201`, o `200` en un replay idempotente).
class OrderConfirmed extends CreateOrderResult {
  const OrderConfirmed(this.order);

  final Order order;
}

/// El pedido quedó en la cola local para enviarse cuando haya red.
class OrderPending extends CreateOrderResult {
  const OrderPending(this.operation);

  final PendingOperation operation;
}

/// El backend rechazó el pedido de forma definitiva (4xx de negocio).
class OrderRejected extends CreateOrderResult {
  const OrderRejected(this.message);

  final String message;
}

/// Estado del historial emitido por `OrderRepositoryImpl.watchOrdersState`.
class OrdersState {
  const OrdersState({
    this.items = const [],
    this.source = DataSource.cache,
    this.lastUpdatedAt,
  });

  final List<Order> items;
  final DataSource source;
  final DateTime? lastUpdatedAt;

  bool get isEmpty => items.isEmpty;
}

/// Contrato congelado de pedidos (docs/plan/mobile/README.md).
abstract class OrderRepository {
  /// Emite primero la caché y luego la refresca en segundo plano.
  Stream<List<Order>> watchOrders();

  /// Crea un pedido o lo deja pendiente de sincronizar.
  ///
  /// [checkoutId] agrupa las operaciones de un mismo checkout en la cola
  /// local (solo se guarda en el teléfono; nunca se envía al backend).
  Future<CreateOrderResult> createOrder({
    required String productCode,
    required int quantity,
    String? checkoutId,
  });

  /// Fuerza un intento de refresco remoto.
  Future<void> refresh();
}
