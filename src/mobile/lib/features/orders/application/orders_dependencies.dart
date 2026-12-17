import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/saga_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/remote/saga_api.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/order_repository_impl.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository_impl.dart';

/// Dependencias externas de la feature de pedidos.
///
/// Se agrupan en un solo objeto para que las pantallas no construyan nada y los
/// tests sustituyan repositorios y conectividad de una vez, sin red ni SQLite.
class OrdersDependencies {
  const OrdersDependencies({
    required this.orders,
    required this.sagas,
    required this.connectivity,
    required this.ordersLastUpdated,
    this.pendingOperations,
  });

  final OrderRepository orders;
  final SagaRepository sagas;
  final ConnectivityService connectivity;

  /// Última sincronización del historial de pedidos (`sync_metadata`).
  final Stream<DateTime?> ordersLastUpdated;

  /// Cola local de escrituras (`pending_operations`): pedidos hechos sin
  /// conexión que todavía no confirmó el backend. `null` = sin cola.
  final Stream<List<PendingOperation>>? pendingOperations;
}

/// Conectividad compartida por la feature (red del dispositivo + probe).
final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ref.watch(connectivityProvider),
);

/// Repositorios y servicios que consumen las pantallas de pedidos.
///
/// Es un [FutureProvider] porque la base SQLite se abre de forma asíncrona;
/// las pantallas muestran carga mientras se resuelve.
final ordersDependenciesProvider = FutureProvider<OrdersDependencies>((
  ref,
) async {
  final database = await ref.watch(appDatabaseProvider).database;
  final dio = ref.watch(dioProvider);
  final connectivity = ref.watch(connectivityServiceProvider);
  final syncMetadata = SyncMetadataDao(database);
  final pendingOperations = PendingOperationDao(database);

  final orders = OrderRepositoryImpl(
    orders: OrderDao(database),
    syncMetadata: syncMetadata,
    pendingOperations: pendingOperations,
    remoteApi: DioOrderApi(dio),
    connectivityService: connectivity,
  );
  final sagas = SagaRepositoryImpl(
    sagas: SagaDao(database),
    syncMetadata: syncMetadata,
    remoteApi: DioSagaApi(dio),
  );
  ref.onDispose(() {
    unawaited(orders.dispose());
    unawaited(sagas.dispose());
  });

  return OrdersDependencies(
    orders: orders,
    sagas: sagas,
    connectivity: connectivity,
    ordersLastUpdated: syncMetadata.watchLastUpdatedAt(SyncResource.orders),
    pendingOperations: pendingOperations.watchPending(),
  );
});

/// Estado de conectividad actual: red del dispositivo y probe del backend.
///
/// El primer valor se fuerza con [ConnectivityService.checkNow] para no mostrar
/// un estado viejo; después se reemiten los cambios. Mientras carga no hay
/// banner (evita parpadeos al abrir la pantalla).
final connectionStatusProvider = StreamProvider<ConnectionStatus>((ref) async* {
  final dependencies = await ref.watch(ordersDependenciesProvider.future);
  yield await dependencies.connectivity.checkNow();
  yield* dependencies.connectivity.changes;
}, retry: noAutomaticRetry);

/// Sin reintentos automáticos: la UI muestra el error y ofrece reintentar.
Duration? noAutomaticRetry(int retryCount, Object error) => null;
