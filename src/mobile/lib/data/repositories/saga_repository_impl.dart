import 'dart:async';

import 'package:sdcc_mobile/data/local/saga_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/remote/saga_api.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/offline_first_watcher.dart';
import 'package:sdcc_mobile/data/repositories/refresh_guard.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';

/// Repositorio de Sagas offline-first (W3).
///
/// Misma estrategia que catálogo y pedidos: se emite la caché con su estado y
/// se refresca `GET /api/orders/{orderNumber}/saga` en segundo plano. El
/// refresco se serializa por número de pedido.
class SagaRepositoryImpl implements SagaRepository {
  SagaRepositoryImpl({
    required SagaDao sagas,
    required SyncMetadataDao syncMetadata,
    required SagaApi remoteApi,
    this.remoteTimeout = const Duration(seconds: 5),
  }) : _sagaDao = sagas,
       _syncMetadataDao = syncMetadata,
       _remote = remoteApi;

  final SagaDao _sagaDao;
  final SyncMetadataDao _syncMetadataDao;
  final SagaApi _remote;

  /// Tiempo máximo que se espera al Gateway antes de servir la caché.
  final Duration remoteTimeout;

  final RefreshGuard _refreshGuard = RefreshGuard();
  final StreamController<DataSource> _sourceController =
      StreamController<DataSource>.broadcast(sync: true);
  DataSource _source = DataSource.cache;

  @override
  Stream<SagaState> watchSaga(String orderNumber) =>
      OfflineFirstWatcher<SagaState>(
        notifier: _sagaDao.changes,
        watchedTables: {SagaDao.table},
        sourceStream: _sourceController.stream,
        reader: () => _readState(orderNumber),
        onStart: () => _refreshQuietly(orderNumber),
      ).watch();

  @override
  Future<void> refresh(String orderNumber) => _refreshQuietly(orderNumber);

  Future<SagaState> _readState(String orderNumber) async {
    final saga = await _sagaDao.findByOrderNumber(orderNumber);
    return SagaState(
      saga: saga,
      source: _source,
      lastUpdatedAt: saga?.updatedAt,
      timeline: SagaTimeline.from(saga),
    );
  }

  Future<void> _refreshQuietly(String orderNumber) async {
    final succeeded = await _refreshGuard.run(
      () => _refreshRemote(orderNumber),
      key: orderNumber,
    );
    _setSource(succeeded ? DataSource.remote : DataSource.cache);
  }

  Future<void> _refreshRemote(String orderNumber) async {
    final saga = await _remote.fetchSaga(orderNumber).timeout(remoteTimeout);
    await _sagaDao.upsert(saga);
    await _syncMetadataDao.setLastUpdatedAt(SyncResource.sagas, DateTime.now());
  }

  void _setSource(DataSource value) {
    _source = value;
    if (!_sourceController.isClosed) {
      _sourceController.add(value);
    }
  }

  /// Libera el notificador de origen (tests; en la app vive con el proceso).
  Future<void> dispose() => _sourceController.close();
}
