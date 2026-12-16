import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/order_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'dao_test_utils.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late OrderDao dao;

  final older = Order(
    id: 1,
    orderNumber: 'ORD-1',
    customerName: 'Ana',
    status: 'CONFIRMED',
    totalAmount: 20,
    createdAt: DateTime.utc(2026, 1, 1),
    items: const [
      OrderItem(
        id: 1,
        productCode: 'SKU-1',
        productName: 'Teclado',
        quantity: 2,
        unitPrice: 10,
        subtotal: 20,
      ),
    ],
  );
  final newer = Order(
    id: 2,
    orderNumber: 'ORD-2',
    customerName: 'Luis',
    status: 'PENDING',
    totalAmount: 99.98,
    createdAt: DateTime.utc(2026, 1, 3),
    items: const [
      OrderItem(
        id: 2,
        productCode: 'SKU-2',
        productName: 'Monitor',
        quantity: 1,
        unitPrice: 79.99,
        subtotal: 79.99,
      ),
      OrderItem(
        id: 3,
        productCode: 'SKU-3',
        productName: 'Cable HDMI',
        quantity: 1,
        unitPrice: 19.99,
        subtotal: 19.99,
      ),
    ],
  );
  final syncedAt = DateTime.utc(2026, 2, 1, 12);

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = OrderDao(await appDatabase.database, changes: changes);
  });

  tearDown(() async {
    await changes.dispose();
    await appDatabase.close();
  });

  test('upsert guarda el pedido con sus líneas', () async {
    await dao.upsert(newer);

    final order = await dao.findById(2);
    expect(order?.orderNumber, 'ORD-2');
    expect(order?.items, hasLength(2));
    expect(order?.items.first.productName, 'Monitor');
    expect(order?.items.first.orderId, 2);
  });

  test('upsert reemplaza las líneas anteriores del pedido', () async {
    await dao.upsert(newer);
    await dao.upsert(
      Order(
        id: 2,
        orderNumber: 'ORD-2',
        customerName: 'Luis',
        status: 'CONFIRMED',
        totalAmount: 79.99,
        createdAt: newer.createdAt,
        items: const [
          OrderItem(
            id: 9,
            productCode: 'SKU-2',
            productName: 'Monitor',
            quantity: 1,
            unitPrice: 79.99,
            subtotal: 79.99,
          ),
        ],
      ),
    );

    final order = await dao.findById(2);
    expect(order?.status, 'CONFIRMED');
    expect(order?.items, hasLength(1));
    expect(order?.items.single.id, 9);
  });

  test('getAll devuelve los pedidos del más reciente al más antiguo', () async {
    await dao.upsert(older);
    await dao.upsert(newer);

    final orders = await dao.getAll();
    expect(orders.map((o) => o.id), [2, 1]);
    expect(orders.first.items, hasLength(2));
    expect(orders.last.items, hasLength(1));
  });

  test('findByOrderNumber localiza el pedido con líneas', () async {
    await dao.upsert(newer);

    final order = await dao.findByOrderNumber('ORD-2');
    expect(order?.id, 2);
    expect(order?.items, hasLength(2));
    expect(await dao.findByOrderNumber('ORD-404'), isNull);
  });

  test('replaceAll vacía el historial anterior y anota sync_metadata',
      () async {
    await dao.upsert(older);

    await dao.replaceAll([newer], syncedAt: syncedAt);

    final orders = await dao.getAll();
    expect(orders.map((o) => o.id), [2]);
    expect(await dao.findById(1), isNull);

    final items = await (await appDatabase.database).query(OrderDao.itemsTable);
    expect(items, hasLength(2));
    expect(items.every((row) => row['order_id'] == 2), isTrue);

    final sync = SyncMetadataDao(await appDatabase.database);
    expect(await sync.lastUpdatedAt(SyncResource.orders), syncedAt);
  });

  test('deleteAll vacía pedidos y líneas', () async {
    await dao.upsert(older);
    await dao.upsert(newer);

    expect(await dao.deleteAll(), 2);
    expect(await dao.getAll(), isEmpty);
    final items = await (await appDatabase.database).query(OrderDao.itemsTable);
    expect(items, isEmpty);
  });

  test('watchAll emite tras un upsert', () async {
    final collector = StreamCollector(dao.watchAll());
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isEmpty);

    await dao.upsert(newer);
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last.single.items, hasLength(2));
  });

  test('watchById sigue un pedido concreto', () async {
    final collector = StreamCollector(dao.watchById(2));
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isNull);

    await dao.upsert(newer);
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last?.orderNumber, 'ORD-2');
  });

  test('pedidos y líneas sobreviven a reabrir la base', () async {
    final directory = await Directory.systemTemp.createTemp('sdcc_order_dao');
    addTearDown(() => directory.delete(recursive: true));

    final first = await openTemporaryDatabase(directory);
    final firstDao = OrderDao(await first.database, changes: DatabaseChanges());
    await firstDao.replaceAll([older, newer], syncedAt: syncedAt);
    await first.close();

    final second = await openTemporaryDatabase(directory);
    addTearDown(second.close);
    final secondDao =
        OrderDao(await second.database, changes: DatabaseChanges());

    final orders = await secondDao.getAll();
    expect(orders, hasLength(2));
    expect(orders.first.orderNumber, 'ORD-2');
    expect(orders.first.items, hasLength(2));

    final secondSync = SyncMetadataDao(await second.database);
    expect(await secondSync.lastUpdatedAt(SyncResource.orders), syncedAt);
  });
}
