import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';

import 'orders_dependencies.dart';

/// Historial de pedidos: caché local primero y refresco del Gateway en segundo
/// plano (lo hace el repositorio al escuchar).
final ordersHistoryProvider = StreamProvider<List<Order>>((ref) async* {
  final dependencies = await ref.watch(ordersDependenciesProvider.future);
  yield* dependencies.orders.watchOrders();
}, retry: noAutomaticRetry);

/// Pedidos hechos sin conexión que siguen en la cola local.
///
/// Es el modelo de lectura de los pendientes: se deriva de `pending_operations`
/// (nunca se escriben en la caché de `orders`, que el refresco reemplaza).
/// Cuando la sincronización los envía, desaparecen solos de aquí.
final pendingOrdersProvider = StreamProvider<List<PendingOperation>>((
  ref,
) async* {
  final dependencies = await ref.watch(ordersDependenciesProvider.future);
  final pending = dependencies.pendingOperations;
  if (pending == null) {
    yield const [];
    return;
  }
  yield* pending;
}, retry: noAutomaticRetry);

/// Fecha de la última sincronización del historial (`sync_metadata`).
final ordersLastUpdatedProvider = StreamProvider<DateTime?>((ref) async* {
  final dependencies = await ref.watch(ordersDependenciesProvider.future);
  yield* dependencies.ordersLastUpdated;
}, retry: noAutomaticRetry);

/// Pedido concreto del historial, o `null` si no está en caché.
///
/// El repositorio solo expone el historial completo, así que el detalle filtra
/// por número de pedido.
final orderByNumberProvider = StreamProvider.family<Order?, String>(
  (ref, orderNumber) async* {
    final dependencies = await ref.watch(ordersDependenciesProvider.future);
    await for (final orders in dependencies.orders.watchOrders()) {
      yield _findByNumber(orders, orderNumber);
    }
  },
  isAutoDispose: true,
  retry: noAutomaticRetry,
);

/// Estado y línea de tiempo de la Saga de un pedido.
final sagaProvider = StreamProvider.family<SagaState, String>(
  (ref, orderNumber) async* {
    final dependencies = await ref.watch(ordersDependenciesProvider.future);
    yield* dependencies.sagas.watchSaga(orderNumber);
  },
  isAutoDispose: true,
  retry: noAutomaticRetry,
);

Order? _findByNumber(List<Order> orders, String orderNumber) {
  for (final order in orders) {
    if (order.orderNumber == orderNumber) return order;
  }
  return null;
}
