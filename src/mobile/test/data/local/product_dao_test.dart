import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/product_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'dao_test_utils.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late ProductDao dao;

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

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = ProductDao(await appDatabase.database, changes: changes);
  });

  tearDown(() async {
    await changes.dispose();
    await appDatabase.close();
  });

  test('upsert guarda productos y reemplaza la misma clave', () async {
    await dao.upsert(laptop);
    await dao.upsert(keyboard);

    var products = await dao.getAll();
    expect(products.map((p) => p.productCode), ['PROD-001', 'PROD-002']);

    await dao.upsert(laptop.copyWithStock(30));
    products = await dao.getAll();
    expect(products, hasLength(2));
    expect(products.first.stock, 30);
  });

  test('findByCode devuelve el producto o null', () async {
    await dao.upsert(keyboard);

    final found = await dao.findByCode('PROD-002');
    expect(found?.name, 'Teclado mecánico');
    expect(await dao.findByCode('NO-EXISTE'), isNull);
  });

  test('replaceAll reemplaza el catálogo y anota sync_metadata', () async {
    await dao.upsert(keyboard);

    await dao.replaceAll([laptop], syncedAt: syncedAt);

    final products = await dao.getAll();
    expect(products.map((p) => p.productCode), ['PROD-001']);

    final sync = SyncMetadataDao(await appDatabase.database);
    expect(await sync.lastUpdatedAt(SyncResource.products), syncedAt);
  });

  test('replaceAll es transaccional: si falla, conserva la caché anterior',
      () async {
    await dao.upsert(keyboard);

    // Dos productos con la misma clave primaria: el batch falla a mitad.
    await expectLater(
      dao.replaceAll([laptop, laptop]),
      throwsA(isA<DatabaseException>()),
    );

    final products = await dao.getAll();
    expect(products.map((p) => p.productCode), ['PROD-002']);

    final sync = SyncMetadataDao(await appDatabase.database);
    expect(await sync.lastUpdatedAt(SyncResource.products), isNull);
  });

  test('deleteAll vacía el catálogo', () async {
    await dao.upsert(laptop);
    await dao.upsert(keyboard);

    expect(await dao.deleteAll(), 2);
    expect(await dao.getAll(), isEmpty);
  });

  test('watchAll emite el estado inicial y tras cada escritura', () async {
    final collector = StreamCollector(dao.watchAll());
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isEmpty);

    await dao.upsert(laptop);
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last.single.productCode, 'PROD-001');

    await dao.upsert(keyboard);
    await waitUntil(() => collector.values.length == 3);
    expect(collector.values.last, hasLength(2));
  });

  test('watchByCode solo emite el producto observado', () async {
    final collector = StreamCollector(dao.watchByCode('PROD-001'));
    addTearDown(collector.cancel);

    await waitUntil(() => collector.values.length == 1);
    expect(collector.values.single, isNull);

    await dao.upsert(laptop);
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last?.name, 'Laptop Pro 16');
  });

  test('los datos y la fecha sobreviven a reabrir la base', () async {
    final directory = await Directory.systemTemp.createTemp('sdcc_product_dao');
    addTearDown(() => directory.delete(recursive: true));

    final first = await openTemporaryDatabase(directory);
    final firstDao =
        ProductDao(await first.database, changes: DatabaseChanges());
    await firstDao.replaceAll([laptop, keyboard], syncedAt: syncedAt);
    await first.close();

    final second = await openTemporaryDatabase(directory);
    addTearDown(second.close);
    final secondDao =
        ProductDao(await second.database, changes: DatabaseChanges());
    final secondSync =
        SyncMetadataDao(await second.database, changes: DatabaseChanges());

    final products = await secondDao.getAll();
    expect(products.map((p) => p.productCode), ['PROD-001', 'PROD-002']);
    expect(products.first.unitPrice, 1899.99);
    expect(await secondSync.lastUpdatedAt(SyncResource.products), syncedAt);
  });
}

/// Copia con stock distinto para probar el reemplazo por clave.
extension on Product {
  Product copyWithStock(int stock) => Product(
        productCode: productCode,
        name: name,
        description: description,
        stock: stock,
        unitPrice: unitPrice,
      );
}
