import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/create_order_handler.dart';
import 'package:sdcc_mobile/data/repositories/pending_operation_types.dart';
import 'package:sdcc_mobile/data/sync/background_sync.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/dao_test_utils.dart';

class _MemoryTokenStore implements TokenStore {
  _MemoryTokenStore(this.token);

  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String token) async => this.token = token;

  @override
  Future<void> clear() async => token = null;
}

class _FakeOrderApi implements OrderApi {
  final List<String> keys = [];
  final List<Exception> failures = [];

  @override
  Future<List<Order>> fetchOrders() async => const [];

  @override
  Future<Order> createOrder(
    CreateOrderCommand command, {
    required String idempotencyKey,
  }) async {
    keys.add(idempotencyKey);
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return Order(
      id: keys.length,
      customerName: 'Demo',
      status: 'CONFIRMED',
      totalAmount: 10,
    );
  }
}

class _RecordingLogger implements AppLogger {
  final List<String> events = [];

  @override
  void log(
    String event, {
    LogLevel level = LogLevel.info,
    Map<String, Object?> fields = const {},
  }) => events.add(event);
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late PendingOperationDao dao;
  late _FakeOrderApi api;
  late _RecordingLogger logger;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = PendingOperationDao(await appDatabase.database, changes: changes);
    api = _FakeOrderApi();
    logger = _RecordingLogger();
  });

  tearDown(() async {
    await changes.dispose();
    await appDatabase.close();
  });

  BackgroundSyncRunner runner({String? token = 'jwt'}) => BackgroundSyncRunner(
    database: appDatabase,
    tokenStore: _MemoryTokenStore(token),
    handlers: [CreateOrderHandler(api)],
    logger: logger,
  );

  Future<int> enqueue(String key) => dao.enqueue(
    PendingOperation(
      type: PendingOperationType.createOrder,
      payload: jsonEncode({'productCode': 'SKU-1', 'quantity': 1}),
      idempotencyKey: key,
      createdAt: DateTime.utc(2026, 1, 1),
    ),
  );

  test('sin sesión no envía nada y da la tarea por terminada', () async {
    await enqueue('key-1');

    expect(await runner(token: null).run(), isTrue);

    expect(api.keys, isEmpty);
    expect(await dao.count(), 1);
    expect(logger.events, contains('sync.background.skipped'));
  });

  test('con la cola vacía termina sin tocar la API', () async {
    expect(await runner().run(), isTrue);
    expect(api.keys, isEmpty);
  });

  test('envía la cola con la misma Idempotency-Key y la vacía', () async {
    await enqueue('key-1');
    await enqueue('key-2');

    expect(await runner().run(), isTrue);

    expect(api.keys, ['key-1', 'key-2']);
    expect(await dao.count(), 0);
    expect(logger.events, containsAll(['sync.sent', 'sync.background.done']));
  });

  test('ante un fallo transitorio no espera: programa y termina', () async {
    await enqueue('key-1');
    api.failures.add(const NetworkException());

    expect(await runner().run(), isTrue);

    expect(api.keys, ['key-1']);
    final stored = (await dao.listPending()).single;
    expect(stored.attempts, 1);
    expect(stored.nextRetryAt, isNotNull);
    expect(logger.events, contains('sync.retry'));
  });

  test('no reenvía pedidos rechazados definitivamente', () async {
    final id = await enqueue('key-rejected');
    await dao.markFailed(id, error: 'Sin stock');

    expect(await runner().run(), isTrue);

    expect(api.keys, isEmpty);
    expect((await dao.listPending()).single.isFailed, isTrue);
  });
}
