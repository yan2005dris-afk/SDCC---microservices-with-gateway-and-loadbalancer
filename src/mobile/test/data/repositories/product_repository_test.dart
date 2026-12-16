import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/product_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/remote/product_api.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/data/repositories/product_repository_impl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/dao_test_utils.dart';

/// Remoto falso: controla respuesta, error y retraso sin tocar la red.
class _FakeProductApi implements ProductApi {
  List<Product> response = const [];
  Object? error;
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<List<Product>> fetchProducts() async {
    calls++;
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    final failure = error;
    if (failure != null) throw failure;
    return response;
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  const laptop = Product(
    productCode: 'PROD-001',
    name: 'Laptop Pro 16',
    description: 'Laptop de 16 pulgadas',
    stock: 18,
    unitPrice: 1899.99,
  );
  const keyboard = Product(
    productCode: 'PROD-002',
    name: 'Teclado mecánico',
    stock: 5,
    unitPrice: 49.99,
  );
  final syncedAt = DateTime.utc(2026, 1, 2, 3, 4, 5);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late ProductDao productDao;
  late SyncMetadataDao syncMetadataDao;
  late _FakeProductApi remote;
  late ProductRepositoryImpl repository;
  StreamCollector<ProductsState>? collector;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    productDao = ProductDao(await appDatabase.database, changes: changes);
    syncMetadataDao = SyncMetadataDao(
      await appDatabase.database,
      changes: changes,
    );
    remote = _FakeProductApi();
    repository = ProductRepositoryImpl(
      products: productDao,
      syncMetadata: syncMetadataDao,
      remoteApi: remote,
      remoteTimeout: const Duration(milliseconds: 100),
    );
  });

  tearDown(() async {
    await collector?.cancel();
    collector = null;
    await repository.dispose();
    await changes.dispose();
    await appDatabase.close();
  });

  test('emite primero la caché con su fecha de última actualización', () async {
    await productDao.upsert(laptop);
    await syncMetadataDao.setLastUpdatedAt(SyncResource.products, syncedAt);
    remote
      ..gate = Completer<void>()
      ..response = [laptop, keyboard];

    collector = StreamCollector(repository.watchProducts());
    await waitUntil(() => collector!.values.isNotEmpty);

    final first = collector!.values.first;
    expect(first.items.map((p) => p.productCode), ['PROD-001']);
    expect(first.source, DataSource.cache);
    expect(first.lastUpdatedAt, syncedAt);
  });

  test(
    'si el Gateway responde reemplaza la caché y marca source remote',
    () async {
      await productDao.upsert(laptop);
      remote.response = [keyboard];

      collector = StreamCollector(repository.watchProducts());
      await waitUntil(
        () => collector!.values.any(
          (s) =>
              s.source == DataSource.remote &&
              s.items.isNotEmpty &&
              s.items.first.productCode == 'PROD-002',
        ),
      );

      final last = collector!.values.lastWhere(
        (s) => s.source == DataSource.remote && s.items.isNotEmpty,
      );
      expect(last.items.map((p) => p.productCode), ['PROD-002']);
      expect(last.source, DataSource.remote);
      expect(last.lastUpdatedAt, isNotNull);
      expect((await productDao.getAll()).single.productCode, 'PROD-002');
    },
  );

  test('si el Gateway falla conserva la caché y marca source cache', () async {
    await productDao.upsert(laptop);
    await syncMetadataDao.setLastUpdatedAt(SyncResource.products, syncedAt);
    remote.error = const NetworkException();

    collector = StreamCollector(repository.watchProducts());
    await waitUntil(() => collector!.values.isNotEmpty);
    await repository.refresh();
    await pumpEventQueue();

    final last = collector!.values.last;
    expect(last.items.map((p) => p.productCode), ['PROD-001']);
    expect(last.source, DataSource.cache);
    expect(last.lastUpdatedAt, syncedAt);
    expect(remote.calls, greaterThanOrEqualTo(1));
  });

  test(
    'un timeout del Gateway se trata como fallo y conserva la caché',
    () async {
      await productDao.upsert(laptop);
      remote.gate = Completer<void>();

      collector = StreamCollector(repository.watchProducts());
      await waitUntil(() => collector!.values.isNotEmpty);
      await repository.refresh();
      await pumpEventQueue();

      expect(collector!.values.last.source, DataSource.cache);
      expect(collector!.values.last.items, hasLength(1));
    },
  );

  test('refresh refleja un cambio del servidor', () async {
    await productDao.upsert(laptop);
    remote.response = [keyboard];

    collector = StreamCollector(repository.watchProducts());
    await waitUntil(() => collector!.values.isNotEmpty);

    await repository.refresh();
    await waitUntil(() => collector!.values.last.source == DataSource.remote);

    expect((await productDao.getAll()).single.productCode, 'PROD-002');
    expect(collector!.values.last.items.single.name, 'Teclado mecánico');
  });

  test('los cambios locales se reemiten por el stream', () async {
    collector = StreamCollector(repository.watchProducts());
    await waitUntil(() => collector!.values.isNotEmpty);

    await productDao.upsert(laptop);
    await waitUntil(() => collector!.values.last.items.isNotEmpty);

    expect(collector!.values.last.items.single.productCode, 'PROD-001');
  });
}
