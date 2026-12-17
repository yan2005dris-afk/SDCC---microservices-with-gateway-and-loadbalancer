import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;

  setUp(() {
    appDatabase = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
  });

  tearDown(() async {
    await appDatabase.close();
  });

  test('crea el esquema v1 con todas las tablas e índices', () async {
    final db = await appDatabase.database;

    expect(await db.getVersion(), AppDatabase.schemaVersion);

    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master "
      "WHERE type = 'table' AND name NOT LIKE 'sqlite_%'",
    );
    expect(
      tables.map((row) => row['name']),
      containsAll([
        'products',
        'orders',
        'order_items',
        'sagas',
        'pending_operations',
        'sync_metadata',
      ]),
    );

    final indices = await db.rawQuery(
      "SELECT name FROM sqlite_master "
      "WHERE type = 'index' AND name NOT LIKE 'sqlite_%'",
    );
    expect(
      indices.map((row) => row['name']),
      containsAll([
        'idx_orders_created_at',
        'idx_pending_operations_created_at',
        'idx_sagas_correlation_id',
      ]),
    );
  });

  test('las columnas respetan el contrato del modelo local', () async {
    final db = await appDatabase.database;

    Future<List<String>> columnsOf(String table) async {
      final rows = await db.rawQuery('PRAGMA table_info($table)');
      return rows.map((row) => row['name']! as String).toList();
    }

    expect(await columnsOf('products'), [
      'product_code',
      'name',
      'description',
      'stock',
      'unit_price',
      'updated_at',
    ]);
    expect(await columnsOf('orders'), [
      'id',
      'order_number',
      'customer_name',
      'status',
      'total_amount',
      'created_at',
    ]);
    expect(await columnsOf('order_items'), [
      'id',
      'order_id',
      'product_code',
      'product_name',
      'quantity',
      'unit_price',
      'subtotal',
    ]);
    expect(await columnsOf('sagas'), [
      'order_number',
      'status',
      'current_step',
      'correlation_id',
      'failure_reason',
      'terminal',
      'updated_at',
    ]);
    expect(await columnsOf('pending_operations'), [
      'id',
      'type',
      'payload',
      'idempotency_key',
      'created_at',
      'attempts',
      'last_error',
      'status',
      'next_retry_at',
    ]);
    expect(await columnsOf('sync_metadata'), ['key', 'value']);
  });

  test('pending_operations arranca con attempts 0 y last_error nulo',
      () async {
    final db = await appDatabase.database;
    final id = await db.insert('pending_operations', {
      'type': 'createOrder',
      'payload': '{"productCode":"SKU-1","quantity":1}',
      'idempotency_key': 'key-1',
      'created_at': '2026-01-01T00:00:00Z',
    });

    final row = (await db.query(
      'pending_operations',
      where: 'id = ?',
      whereArgs: [id],
    ))
        .single;

    expect(row['attempts'], 0);
    expect(row['last_error'], isNull);
    expect(row['status'], 'pending');
    expect(row['next_retry_at'], isNull);
  });

  test('migra una base v1 instalada a v2 sin perder la cola', () async {
    final path = p.join(
      (await Directory.systemTemp.createTemp('sdcc_v1_')).path,
      'v1.db',
    );
    addTearDown(() => databaseFactoryFfi.deleteDatabase(path));

    // Base v1 tal como la dejó la versión anterior de la app.
    final v1 = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
CREATE TABLE pending_operations(
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  type TEXT,
  payload TEXT,
  idempotency_key TEXT UNIQUE,
  created_at TEXT,
  attempts INTEGER NOT NULL DEFAULT 0,
  last_error TEXT
)''');
          await db.insert('pending_operations', {
            'type': 'CREATE_ORDER',
            'payload': '{"productCode":"SKU-1","quantity":1}',
            'idempotency_key': 'key-v1',
            'created_at': '2026-01-01T00:00:00Z',
            'attempts': 3,
          });
        },
      ),
    );
    await v1.close();

    final upgraded = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: path,
    );
    addTearDown(upgraded.close);
    final db = await upgraded.database;

    expect(await db.getVersion(), 2);
    final row = (await db.query('pending_operations')).single;
    expect(row['idempotency_key'], 'key-v1');
    expect(row['attempts'], 3);
    expect(row['status'], 'pending');
    expect(row['next_retry_at'], isNull);
  });

  test('orders.order_number y pending_operations.idempotency_key son únicos',
      () async {
    final db = await appDatabase.database;

    await db.insert('orders', {'id': 1, 'order_number': 'ORD-1'});
    await expectLater(
      db.insert('orders', {'id': 2, 'order_number': 'ORD-1'}),
      throwsA(isA<DatabaseException>()),
    );

    await db.insert('pending_operations', {'idempotency_key': 'key-1'});
    await expectLater(
      db.insert('pending_operations', {'idempotency_key': 'key-1'}),
      throwsA(isA<DatabaseException>()),
    );
  });

  test('reabrir la misma base conserva los datos', () async {
    final directory = await Directory.systemTemp.createTemp('sdcc_db_test');
    addTearDown(() => directory.delete(recursive: true));
    final dbPath = p.join(directory.path, 'reopen.db');

    final first = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    final firstDb = await first.database;
    await firstDb.insert('sync_metadata', {
      'key': 'products',
      'value': '2026-01-01T00:00:00Z',
    });
    await first.close();

    final second = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    addTearDown(second.close);
    final rows = await (await second.database).query('sync_metadata');

    expect(rows.single['value'], '2026-01-01T00:00:00Z');
  });
}
