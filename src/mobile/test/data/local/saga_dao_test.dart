import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/saga_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/saga.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'dao_test_utils.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late SagaDao dao;

  final completed = Saga(
    orderNumber: 'ORD-1',
    status: 'COMPLETED',
    currentStep: 'NOTIFY',
    correlationId: 'corr-1',
    terminal: true,
    updatedAt: DateTime.utc(2026, 1, 1, 10),
  );
  final inProgress = Saga(
    orderNumber: 'ORD-2',
    status: 'IN_PROGRESS',
    currentStep: 'RESERVE_STOCK',
    correlationId: 'corr-2',
    updatedAt: DateTime.utc(2026, 1, 2, 10),
  );
  final syncedAt = DateTime.utc(2026, 3, 1);

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = SagaDao(await appDatabase.database, changes: changes);
  });

  tearDown(() async {
    await changes.dispose();
    await appDatabase.close();
  });

  test('upsert guarda y actualiza una Saga por pedido', () async {
    await dao.upsert(inProgress);

    var saga = await dao.findByOrderNumber('ORD-2');
    expect(saga?.status, 'IN_PROGRESS');
    expect(saga?.terminal, isFalse);

    await dao.upsert(
      Saga(
        orderNumber: 'ORD-2',
        status: 'COMPLETED',
        currentStep: 'NOTIFY',
        correlationId: 'corr-2',
        terminal: true,
        updatedAt: DateTime.utc(2026, 1, 2, 11),
      ),
    );

    saga = await dao.findByOrderNumber('ORD-2');
    expect(saga?.status, 'COMPLETED');
    expect(saga?.terminal, isTrue);
    expect(await dao.getAll(), hasLength(1));
  });

  test('replaceAll reemplaza las Sagas y anota sync_metadata', () async {
    await dao.upsert(inProgress);

    await dao.replaceAll([completed], syncedAt: syncedAt);

    final sagas = await dao.getAll();
    expect(sagas.map((s) => s.orderNumber), ['ORD-1']);
    expect(await dao.findByOrderNumber('ORD-2'), isNull);

    final sync = SyncMetadataDao(await appDatabase.database);
    expect(await sync.lastUpdatedAt(SyncResource.sagas), syncedAt);
  });

  test('watchByOrderNumber emite el estado inicial y los cambios', () async {
    final collector = StreamCollector(dao.watchByOrderNumber('ORD-1'));
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isNull);

    await dao.upsert(completed);
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last?.terminal, isTrue);
  });

  test('la Saga sobrevive a reabrir la base', () async {
    final directory = await Directory.systemTemp.createTemp('sdcc_saga_dao');
    addTearDown(() => directory.delete(recursive: true));

    final first = await openTemporaryDatabase(directory);
    final firstDao = SagaDao(await first.database, changes: DatabaseChanges());
    await firstDao.replaceAll([completed, inProgress], syncedAt: syncedAt);
    await first.close();

    final second = await openTemporaryDatabase(directory);
    addTearDown(second.close);
    final secondDao =
        SagaDao(await second.database, changes: DatabaseChanges());

    final saga = await secondDao.findByOrderNumber('ORD-1');
    expect(saga?.status, 'COMPLETED');
    expect(saga?.terminal, isTrue);
    expect(saga?.updatedAt, DateTime.utc(2026, 1, 1, 10));
  });
}
