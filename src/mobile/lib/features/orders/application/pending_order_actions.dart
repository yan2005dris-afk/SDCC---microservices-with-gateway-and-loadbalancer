import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';

/// Devuelve una línea al carrito (lo implementa `CartController.restoreLine`).
typedef RestoreCartLine =
    Future<void> Function({
      required String productCode,
      required int quantity,
    });

/// Borra de la cola la operación con esa id.
typedef DiscardPendingOperation = Future<void> Function(int id);

/// Decisiones del usuario sobre un pedido que el servidor rechazó.
///
/// La cola nunca descarta sola un rechazo definitivo (D12): el pedido queda
/// visible en «Mis pedidos» hasta que el usuario lo restaura o lo descarta.
class PendingOrderActions {
  const PendingOrderActions({
    required this._restoreLine,
    required this._discard,
  });

  final RestoreCartLine _restoreLine;
  final DiscardPendingOperation _discard;

  /// Devuelve la línea al carrito y después la quita de la cola.
  ///
  /// El orden es deliberado: si la app se cierra entre los dos pasos, la
  /// operación sigue visible como rechazada y nunca se pierde la línea.
  Future<void> restoreToCart(PendingOperation operation) async {
    final payload = operation.payloadJson;
    final productCode = payload?['productCode'];
    final quantity = payload?['quantity'];
    if (productCode is String &&
        productCode.isNotEmpty &&
        quantity is int &&
        quantity > 0) {
      await _restoreLine(productCode: productCode, quantity: quantity);
    }
    await _discard(operation.id!);
  }

  /// Quita la operación de la cola sin tocar el carrito.
  Future<void> discard(PendingOperation operation) =>
      _discard(operation.id!);
}

/// Acciones sobre pedidos rechazados; los tests sustituyen este provider.
final pendingOrderActionsProvider = Provider<PendingOrderActions>((ref) {
  return PendingOrderActions(
    restoreLine: ({required productCode, required quantity}) => ref
        .read(cartControllerProvider.notifier)
        .restoreLine(productCode: productCode, quantity: quantity),
    discard: (id) async {
      final database = await ref.read(appDatabaseProvider).database;
      await PendingOperationDao(database).delete(id);
    },
  );
});
