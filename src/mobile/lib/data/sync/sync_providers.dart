import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/create_order_handler.dart';

import 'pending_operation_handler.dart';
import 'sync_service.dart';
import 'sync_status.dart';

/// Conectividad que usa el sincronizador.
///
/// Es la conectividad única de la app: la sincronización ve exactamente el
/// mismo estado que las pantallas.
final syncConnectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ref.watch(connectivityProvider),
);

/// Manejadores registrados por tipo de operación de la cola.
///
/// Para diferir un tipo nuevo de escritura basta con añadir aquí su manejador:
/// el motor de sincronización no cambia.
final pendingOperationHandlersProvider =
    Provider<List<PendingOperationHandler>>(
      (ref) => [CreateOrderHandler(DioOrderApi(ref.watch(dioProvider)))],
    );

/// Servicio de sincronización de la cola, vivo mientras alguien lo observe.
///
/// Al construirse arranca la escucha de conectividad: en cuanto el backend
/// vuelve a estar en línea, la cola pendiente se vacía sola.
final syncServiceProvider = FutureProvider<PendingSync>((ref) async {
  final database = await ref.watch(appDatabaseProvider).database;
  final service = SyncService(
    pendingOperations: PendingOperationDao(database),
    connectivity: ref.watch(syncConnectivityServiceProvider),
    handlers: ref.watch(pendingOperationHandlersProvider),
    logger: ref.watch(appLoggerProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  service.start();
  return service;
});

/// Estado de sincronización para la UI (pendientes, fallidas, reintento).
final syncStatusProvider = StreamProvider<SyncStatus>((ref) async* {
  final sync = await ref.watch(syncServiceProvider.future);
  yield sync.currentStatus;
  yield* sync.status;
});
