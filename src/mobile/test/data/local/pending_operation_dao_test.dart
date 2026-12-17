import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'dao_test_utils.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late PendingOperationDao dao;

  PendingOperation operation({
    String key = 'key-1',
    String type = 'createOrder',
    DateTime? createdAt,
  }) =>
      PendingOperation(
        type: type,
        payload: '{"productCode":"SKU-1","quantity":1}',
        idempotencyKey: key,
        createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
      );

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = PendingOperationDao(await appDatabase.database, changes: changes);
  });

  tearDown(() async {
    await changes.dispose();
    await appDatabase.close();
  });

  test('enqueue guarda la operación y es idempotente por clave', () async {
    final firstId = await dao.enqueue(operation());
    final secondId = await dao.enqueue(operation());

    expect(secondId, firstId);
    expect(await dao.count(), 1);

    final stored = await dao.findByIdempotencyKey('key-1');
    expect(stored?.attempts, 0);
    expect(stored?.payloadJson, {'productCode': 'SKU-1', 'quantity': 1});
  });

  test('listPending devuelve FIFO por fecha de creación', () async {
    await dao.enqueue(
      operation(key: 'key-2', createdAt: DateTime.utc(2026, 1, 2)),
    );
    await dao.enqueue(
      operation(key: 'key-1', createdAt: DateTime.utc(2026, 1, 1)),
    );

    final pending = await dao.listPending();
    expect(pending.map((op) => op.idempotencyKey), ['key-1', 'key-2']);
  });

  test('markAttempt suma intentos y guarda el último error', () async {
    final id = await dao.enqueue(operation());

    await dao.markAttempt(id, error: 'timeout');
    await dao.markAttempt(id, error: 'sin red');

    final stored = await dao.findById(id);
    expect(stored?.attempts, 2);
    expect(stored?.lastError, 'sin red');
  });

  test('markRetry programa el reintento y sigue pendiente', () async {
    final id = await dao.enqueue(operation());
    final retryAt = DateTime.utc(2026, 12, 17, 10, 0, 4);

    await dao.markRetry(id, error: 'sin red', nextRetryAt: retryAt);

    final stored = await dao.findById(id);
    expect(stored?.attempts, 1);
    expect(stored?.lastError, 'sin red');
    expect(stored?.status, PendingOperationStatus.pending);
    expect(stored?.nextRetryAt, retryAt);
    expect(stored?.isDueAt(DateTime.utc(2026, 12, 17, 10)), isFalse);
    expect(stored?.isDueAt(retryAt), isTrue);
  });

  test('markFailed la marca rechazada y resetForManualRetry la devuelve',
      () async {
    final id = await dao.enqueue(operation());
    await dao.markRetry(
      id,
      error: 'sin red',
      nextRetryAt: DateTime.utc(2026, 12, 17),
    );

    await dao.markFailed(id, error: 'Sin stock');
    var stored = await dao.findById(id);
    expect(stored?.status, PendingOperationStatus.failed);
    expect(stored?.nextRetryAt, isNull);
    expect(stored?.attempts, 2);
    expect(stored?.isDueAt(DateTime.utc(2030)), isFalse);

    await dao.resetForManualRetry();
    stored = await dao.findById(id);
    expect(stored?.status, PendingOperationStatus.pending);
    expect(stored?.lastError, 'Sin stock');
  });

  test('delete y clear vacían la cola', () async {
    final first = await dao.enqueue(operation(key: 'key-1'));
    await dao.enqueue(operation(key: 'key-2'));

    await dao.delete(first);
    expect(await dao.count(), 1);

    await dao.clear();
    expect(await dao.count(), 0);
    expect(await dao.listPending(), isEmpty);
  });

  test('watchPending emite la cola tras encolar y borrar', () async {
    final collector = StreamCollector(dao.watchPending());
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isEmpty);

    final id = await dao.enqueue(operation());
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last.single.id, id);

    await dao.delete(id);
    await waitUntil(() => collector.values.length == 3);
    expect(collector.values.last, isEmpty);
  });
}
