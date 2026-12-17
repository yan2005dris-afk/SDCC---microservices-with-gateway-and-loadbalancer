import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';

/// Servicio de conectividad que consume el perfil.
///
/// Delegado en la conectividad única de la app (`app/providers.dart`), para
/// que el perfil nunca contradiga a otras pantallas. Los tests lo sustituyen
/// por un doble.
final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ref.watch(connectivityProvider),
);

/// Estado de conexión: el actual y cada cambio publicado por el servicio.
final connectionStatusProvider = StreamProvider<ConnectionStatus>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield service.current;
  yield* service.changes;
});

/// DAO de marcas de sincronización sobre la base local de la app.
final syncMetadataDaoProvider = FutureProvider<SyncMetadataDao>((ref) async {
  final database = await ref.watch(appDatabaseProvider).database;
  return SyncMetadataDao(database);
});

/// DAO de la cola de operaciones pendientes de enviar.
final pendingOperationDaoProvider = FutureProvider<PendingOperationDao>((
  ref,
) async {
  final database = await ref.watch(appDatabaseProvider).database;
  return PendingOperationDao(database);
});

/// Última sincronización por recurso.
///
/// Se relee al cambiar `sync_metadata`, así que refleja lo que haya en local
/// después de cualquier `replaceAll` de los repositorios.
final lastSyncByResourceProvider = StreamProvider<Map<String, DateTime>>((
  ref,
) async* {
  final dao = await ref.watch(syncMetadataDaoProvider.future);
  yield* dao.watch(dao.readAll);
});

/// Número de operaciones pendientes en la cola local.
///
/// Observa `pending_operations`: al encolarse, enviarse o descartarse una
/// operación el contador se actualiza solo.
final pendingOperationsCountProvider = StreamProvider<int>((ref) async* {
  final dao = await ref.watch(pendingOperationDaoProvider.future);
  yield* dao.watch(dao.count);
});
