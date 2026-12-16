import 'dart:async';

import 'package:sdcc_mobile/data/local/product_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/remote/product_api.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/offline_first_watcher.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/data/repositories/refresh_guard.dart';

/// Repositorio de catálogo offline-first (W3, S4).
///
/// Estrategia de lectura (plan maestro, «Flujos clave»):
/// 1. Emite la caché de SQLite con su fecha de `sync_metadata`.
/// 2. Intenta el Gateway con timeout de [remoteTimeout].
/// 3. Si responde, reemplaza la caché en una transacción (el DAO anota la
///    fecha) y el estado pasa a [DataSource.remote].
/// 4. Si falla, conserva la caché y el estado queda en [DataSource.cache].
class ProductRepositoryImpl implements ProductRepository {
  ProductRepositoryImpl({
    required ProductDao products,
    required SyncMetadataDao syncMetadata,
    required ProductApi remoteApi,
    this.remoteTimeout = const Duration(seconds: 5),
  }) : _productDao = products,
       _syncMetadataDao = syncMetadata,
       _remote = remoteApi;

  final ProductDao _productDao;
  final SyncMetadataDao _syncMetadataDao;
  final ProductApi _remote;

  /// Tiempo máximo que se espera al Gateway antes de servir la caché.
  final Duration remoteTimeout;

  final RefreshGuard _refreshGuard = RefreshGuard();
  final StreamController<DataSource> _sourceController =
      StreamController<DataSource>.broadcast(sync: true);
  DataSource _source = DataSource.cache;

  @override
  Stream<ProductsState> watchProducts() => OfflineFirstWatcher<ProductsState>(
    notifier: _productDao.changes,
    watchedTables: {ProductDao.table, SyncMetadataDao.table},
    sourceStream: _sourceController.stream,
    reader: _readState,
    onStart: _refreshQuietly,
  ).watch();

  @override
  Future<void> refresh() => _refreshQuietly();

  Future<ProductsState> _readState() async => ProductsState(
    items: await _productDao.getAll(),
    source: _source,
    lastUpdatedAt: await _syncMetadataDao.lastUpdatedAt(SyncResource.products),
  );

  /// Refresca sin propagar el error: el estado del stream indica el origen.
  Future<void> _refreshQuietly() async {
    final succeeded = await _refreshGuard.run(_refreshRemote);
    _setSource(succeeded ? DataSource.remote : DataSource.cache);
  }

  Future<void> _refreshRemote() async {
    final products = await _remote.fetchProducts().timeout(remoteTimeout);
    await _productDao.replaceAll(products);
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
