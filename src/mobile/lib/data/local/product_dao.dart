import 'package:sqflite/sqflite.dart';

import '../models/product.dart';
import 'local_dao.dart';
import 'sync_metadata_dao.dart';

/// Acceso local al catálogo de productos (`products`).
///
/// Lecturas ordenadas por nombre para que la UI y los tests sean estables.
/// `replaceAll` refresca el catálogo completo en una transacción y anota la
/// fecha en `sync_metadata`; `upsert` solo toca la fila.
class ProductDao extends LocalDao {
  ProductDao(super.database, {super.changes});

  static const table = 'products';

  @override
  Set<String> get tables => const {table};

  /// Todos los productos, ordenados por nombre.
  Future<List<Product>> getAll() async {
    final rows = await database.query(
      table,
      orderBy: 'name COLLATE NOCASE, product_code',
    );
    return rows.map(Product.fromRow).toList(growable: false);
  }

  /// Stream del catálogo completo.
  Stream<List<Product>> watchAll() => watch(getAll);

  /// Producto por código, o `null` si no está en caché.
  Future<Product?> findByCode(String productCode) async {
    final rows = await database.query(
      table,
      where: 'product_code = ?',
      whereArgs: [productCode],
      limit: 1,
    );
    return rows.isEmpty ? null : Product.fromRow(rows.single);
  }

  /// Stream de un producto concreto.
  Stream<Product?> watchByCode(String productCode) =>
      watch(() => findByCode(productCode));

  /// Inserta o reemplaza [product]; `updated_at` queda con [updatedAt] (o
  /// ahora).
  Future<void> upsert(Product product, {DateTime? updatedAt}) async {
    await database.insert(
      table,
      {
        ...product.toMap(),
        'updated_at': _timestamp(updatedAt),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanged();
  }

  /// Reemplaza todo el catálogo por [products] en una transacción.
  ///
  /// Si algo falla no se pierde la caché anterior. Al terminar anota
  /// [syncedAt] (o ahora) en `sync_metadata` con la clave
  /// [SyncResource.products].
  Future<void> replaceAll(
    Iterable<Product> products, {
    DateTime? syncedAt,
  }) async {
    final items = products.toList(growable: false);
    final timestamp = (syncedAt ?? DateTime.now()).toUtc();
    await database.transaction((txn) async {
      await txn.delete(table);
      final batch = txn.batch();
      for (final product in items) {
        batch.insert(table, {
          ...product.toMap(),
          'updated_at': timestamp.toIso8601String(),
        });
      }
      await batch.commit(noResult: true);
      await SyncMetadataDao.writeWithin(txn, SyncResource.products, timestamp);
    });
    notifyChanged(const [SyncMetadataDao.table]);
  }

  /// Vacía el catálogo y devuelve cuántas filas se borraron.
  Future<int> deleteAll() async {
    final deleted = await database.delete(table);
    notifyChanged();
    return deleted;
  }

  static String _timestamp(DateTime? value) =>
      (value ?? DateTime.now()).toUtc().toIso8601String();
}
