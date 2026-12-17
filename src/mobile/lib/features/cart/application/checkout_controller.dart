import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/order_repository_impl.dart';
import 'package:uuid/uuid.dart';

import '../domain/cart.dart';
import '../domain/checkout_outcome.dart';
import '../data/cart_storage.dart';
import 'cart_controller.dart';

/// Repositorio de pedidos que usa el checkout.
///
/// La app todavía no expone un provider compartido de pedidos: se construye
/// aquí sobre la base local y el dio del Gateway para que el checkout sea
/// autónomo. Los tests lo sustituyen por un repositorio falso.
final checkoutOrderRepositoryProvider = FutureProvider<OrderRepository>((
  ref,
) async {
  final database = await ref.watch(appDatabaseProvider).database;
  return OrderRepositoryImpl(
    orders: OrderDao(database),
    syncMetadata: SyncMetadataDao(database),
    pendingOperations: PendingOperationDao(database),
    remoteApi: DioOrderApi(ref.watch(dioProvider)),
  );
});

/// Estado del último intento de checkout (`null` = listo para enviar).
///
/// Se descarta al salir de la pantalla: el resultado es efímero y la verdad
/// duradera vive en la cola local y en el historial de pedidos.
final checkoutControllerProvider =
    AsyncNotifierProvider<CheckoutController, CheckoutOutcome?>(
      CheckoutController.new,
      isAutoDispose: true,
    );

/// Genera el identificador de cada checkout (inyectable en tests).
final checkoutIdGeneratorProvider = Provider<String Function()>(
  (ref) =>
      () => const Uuid().v4(),
);

/// Envía las líneas del carrito y clasifica el resultado sin falsos éxitos.
class CheckoutController extends AsyncNotifier<CheckoutOutcome?> {
  @override
  Future<CheckoutOutcome?> build() async => null;

  /// Confirma el carrito actual; no hace nada si está vacío o ya en curso.
  Future<void> submit() async {
    if (state.isLoading) return;
    final cart = ref.read(cartControllerProvider).value ?? const Cart();
    if (cart.isEmpty) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _submit(cart));
  }

  Future<CheckoutOutcome> _submit(Cart cart) async {
    final storage = ref.read(cartStorageProvider);
    final checkoutId = ref.read(checkoutIdGeneratorProvider)();
    // Diario de recuperación: si la app se cierra antes de vaciar el carrito,
    // al arrancar se reconcilia con la cola por este id.
    await _journal(storage, checkoutId);
    try {
      return await _sendLines(cart, checkoutId);
    } finally {
      await _journal(storage, null);
    }
  }

  Future<CheckoutOutcome> _sendLines(Cart cart, String checkoutId) async {
    final repository = await ref.read(checkoutOrderRepositoryProvider.future);
    final confirmed = <Order>[];
    final pending = <PendingOperation>[];
    String? rejection;

    for (final item in cart.items) {
      final result = await repository.createOrder(
        productCode: item.productCode,
        quantity: item.quantity,
        checkoutId: checkoutId,
      );
      switch (result) {
        case OrderConfirmed(:final order):
          confirmed.add(order);
        case OrderPending(:final operation):
          pending.add(operation);
        case OrderRejected(:final message):
          rejection = message;
      }
      // Un rechazo definitivo detiene el envío del resto de líneas.
      if (rejection != null) break;
    }

    if (rejection != null) {
      return CheckoutRejected(
        rejection,
        confirmedOrders: confirmed,
        pendingOperations: pending,
      );
    }
    // Cada línea quedó confirmada o registrada en la cola durable con su
    // Idempotency-Key: el carrito ya no hace falta. Conservarlo permitiría
    // volver a comprar lo mismo y duplicar el pedido.
    if (ref.mounted) {
      await ref.read(cartControllerProvider.notifier).clear();
    }
    if (pending.isNotEmpty) {
      return CheckoutPending(
        confirmedOrders: confirmed,
        pendingOperations: pending,
      );
    }
    return CheckoutConfirmed(confirmedOrders: confirmed);
  }

  static Future<void> _journal(CartStorage storage, String? checkoutId) async {
    try {
      await storage.saveCheckoutInProgress(checkoutId);
    } catch (_) {
      // Best effort: sin diario solo se pierde la reconciliación tras un
      // cierre inesperado, nunca el pedido.
    }
  }

  /// Vuelve al estado inicial para reintentar tras un rechazo o un error.
  void reset() => state = const AsyncData(null);
}
