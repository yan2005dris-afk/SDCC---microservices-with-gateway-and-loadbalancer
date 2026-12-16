import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'dao_test_utils.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late SyncMetadataDao dao;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = SyncMetadataDao(await appDatabase.database, changes: changes);
  });

  tearDown(() async {
    await changes.dispose();
    await appDatabase.close();
  });

  test('lastUpdatedAt es null si el recurso nunca se sincronizó', () async {
    expect(await dao.lastUpdatedAt(SyncResource.products), isNull);
  });

  test('setLastUpdatedAt guarda, sobrescribe y normaliza a UTC', () async {
    final first = DateTime.parse('2026-01-01T10:00:00-05:00');
    await dao.setLastUpdatedAt(SyncResource.products, first);

    expect(
      await dao.lastUpdatedAt(SyncResource.products),
      DateTime.utc(2026, 1, 1, 15),
    );

    final second = DateTime.utc(2026, 2, 2);
    await dao.setLastUpdatedAt(SyncResource.products, second);
    expect(await dao.lastUpdatedAt(SyncResource.products), second);

    // Otros recursos no se ven afectados.
    expect(await dao.lastUpdatedAt(SyncResource.orders), isNull);
  });

  test('readAll devuelve todas las marcas válidas', () async {
    await dao.setLastUpdatedAt(SyncResource.products, DateTime.utc(2026, 1, 1));
    await dao.setLastUpdatedAt(SyncResource.orders, DateTime.utc(2026, 1, 2));

    final all = await dao.readAll();
    expect(all.keys, containsAll(['products', 'orders']));
    expect(all['orders'], DateTime.utc(2026, 1, 2));
  });

  test('watchLastUpdatedAt emite null y luego cada cambio', () async {
    final collector = StreamCollector(
      dao.watchLastUpdatedAt(SyncResource.sagas),
    );
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isNull);

    final timestamp = DateTime.utc(2026, 4, 1);
    await dao.setLastUpdatedAt(SyncResource.sagas, timestamp);
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last, timestamp);
  });

  test('clear y clearAll borran marcas', () async {
    await dao.setLastUpdatedAt(SyncResource.products, DateTime.utc(2026, 1, 1));
    await dao.setLastUpdatedAt(SyncResource.orders, DateTime.utc(2026, 1, 2));

    await dao.clear(SyncResource.products);
    expect(await dao.lastUpdatedAt(SyncResource.products), isNull);
    expect(await dao.lastUpdatedAt(SyncResource.orders), isNotNull);

    await dao.clearAll();
    expect(await dao.readAll(), isEmpty);
  });
}
