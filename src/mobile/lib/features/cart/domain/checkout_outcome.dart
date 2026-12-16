import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';

/// Resultado de un intento de checkout, agregado por línea del carrito.
///
/// El carrito puede tener varias líneas y `POST /api/orders` crea un pedido por
/// producto: el resultado resume lo que pasó con todas.
sealed class CheckoutOutcome {
  const CheckoutOutcome({
    this.confirmedOrders = const [],
    this.pendingOperations = const [],
  });

  /// Pedidos que el backend confirmó en este intento.
  final List<Order> confirmedOrders;

  /// Operaciones que quedaron en la cola local para sincronizarse después.
  final List<PendingOperation> pendingOperations;
}

/// Todas las líneas fueron confirmadas por el backend.
class CheckoutConfirmed extends CheckoutOutcome {
  const CheckoutConfirmed({super.confirmedOrders});
}

/// Al menos una línea quedó en cola: todavía no hay pedido confirmado.
class CheckoutPending extends CheckoutOutcome {
  const CheckoutPending({super.confirmedOrders, super.pendingOperations});
}

/// El backend rechazó una línea con un mensaje definitivo.
class CheckoutRejected extends CheckoutOutcome {
  const CheckoutRejected(
    this.message, {
    super.confirmedOrders,
    super.pendingOperations,
  });

  /// Mensaje del servidor, listo para mostrarse.
  final String message;
}
