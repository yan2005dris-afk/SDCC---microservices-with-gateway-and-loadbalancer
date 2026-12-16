import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/features/profile/application/profile_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late ProviderContainer container;

  setUp(() async {
    appDatabase = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(appDatabase)],
    );
  });

  tearDown(() async {
    container.dispose();
    await appDatabase.close();
  });

  test('lastSyncByResource refleja las marcas locales y sus cambios', () async {
    final dao = SyncMetadataDao(await appDatabase.database);
    final values = <Map<String, DateTime>>[];
    container.listen(lastSyncByResourceProvider, (_, next) {
      final value = next.value;
      if (value != null) values.add(value);
    }, fireImmediately: true);

    await waitUntil(() => values.isNotEmpty);
    expect(values.last, isEmpty);

    await dao.setLastUpdatedAt(
      SyncResource.products,
      DateTime.utc(2026, 1, 2, 3, 4),
    );
    await waitUntil(() => values.last.containsKey(SyncResource.products));
    expect(values.last[SyncResource.products], DateTime.utc(2026, 1, 2, 3, 4));

    await dao.setLastUpdatedAt(SyncResource.orders, DateTime.utc(2026, 2, 3));
    await waitUntil(() => values.last.containsKey(SyncResource.orders));
    // La marca anterior sigue ahí: readAll devuelve el mapa completo.
    expect(values.last[SyncResource.products], DateTime.utc(2026, 1, 2, 3, 4));
  });

  test('pendingOperationsCount refleja la cola local', () async {
    final dao = PendingOperationDao(await appDatabase.database);
    final values = <int>[];
    container.listen(pendingOperationsCountProvider, (_, next) {
      final value = next.value;
      if (value != null) values.add(value);
    }, fireImmediately: true);

    await waitUntil(() => values.isNotEmpty);
    expect(values.last, 0);

    await dao.enqueue(_operation('k1'));
    await waitUntil(() => values.last == 1);

    await dao.enqueue(_operation('k2'));
    await waitUntil(() => values.last == 2);

    await dao.clear();
    await waitUntil(() => values.last == 0);
  });
}

PendingOperation _operation(String key) => PendingOperation(
  type: 'CREATE_ORDER',
  payload: '{}',
  idempotencyKey: key,
  createdAt: DateTime.utc(2026, 1, 1),
);

/// Espera hasta que [condition] se cumpla; falla el test si no ocurre.
Future<void> waitUntil(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await pumpEventQueue(times: 1);
  }
  expect(condition(), isTrue, reason: 'La condición no se cumplió a tiempo');
}
