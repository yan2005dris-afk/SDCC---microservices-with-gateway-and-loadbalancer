import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/connectivity/connectivity_service.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';

import 'sync_service.dart';
import 'sync_status.dart';

/// Conectividad que usa el sincronizador.
///
/// La app todavía no expone un proveedor global de conectividad: cada feature
/// crea el suyo (catálogo, pedidos, perfil). Aquí se repite el patrón para que
/// la sincronización no dependa de una feature concreta.
final syncConnectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = DefaultConnectivityService();
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Servicio de sincronización de la cola, vivo mientras alguien lo observe.
///
/// Al construirse arranca la escucha de conectividad: en cuanto el backend
/// vuelve a estar en línea, la cola pendiente se vacía sola.
final syncServiceProvider = FutureProvider<PendingSync>((ref) async {
  final database = await ref.watch(appDatabaseProvider).database;
  final service = SyncService(
    pendingOperations: PendingOperationDao(database),
    connectivity: ref.watch(syncConnectivityServiceProvider),
    orderApi: DioOrderApi(ref.watch(dioProvider)),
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
