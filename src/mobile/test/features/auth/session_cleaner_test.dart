import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/features/auth/data/session_cleaner.dart';
import 'package:sdcc_mobile/features/auth/data/session_preferences.dart';

import 'support/auth_fakes.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase database;
  late FakeTokenStore tokenStore;
  late LocalSessionCleaner cleaner;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesSessionPreferences.emailKey: 'demo@sdcc.local',
      'otra.preferencia': 'valor',
    });
    database = AppDatabase(
      factory: databaseFactoryFfi,
      databasePath: inMemoryDatabasePath,
    );
    tokenStore = FakeTokenStore('token-secreto');
    cleaner = LocalSessionCleaner(
      tokenStore: tokenStore,
      database: database,
      preferences: SharedPreferencesSessionPreferences(),
    );
  });

  tearDown(() => database.close());

  test('borra token, preferencias y todas las tablas locales', () async {
    final db = await database.database;
    await db.insert('products', {
      'product_code': 'SKU-1',
      'name': 'Producto',
      'stock': 3,
      'unit_price': 10.0,
    });
    await db.insert('orders', {'id': 1, 'order_number': 'ORD-1'});
    await db.insert('order_items', {'id': 1, 'order_id': 1});
    await db.insert('sagas', {'order_number': 'ORD-1', 'status': 'COMPLETED'});
    await db.insert('pending_operations', {'idempotency_key': 'key-1'});
    await db.insert('sync_metadata', {'key': 'products', 'value': 'ayer'});

    await cleaner.clear();

    expect(tokenStore.token, isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
    for (final table in AppDatabase.dataTableNames) {
      expect(await db.query(table), isEmpty, reason: table);
    }
  });

  test('conserva el esquema: se puede volver a usar tras limpiar', () async {
    await cleaner.clear();

    final db = await database.database;
    await db.insert('products', {'product_code': 'SKU-2'});

    expect(await db.query('products'), hasLength(1));
    expect(await db.getVersion(), AppDatabase.schemaVersion);
  });
}
