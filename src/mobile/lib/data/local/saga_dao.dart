import 'package:sqflite/sqflite.dart';

import '../models/saga.dart';
import 'local_dao.dart';
import 'sync_metadata_dao.dart';

/// Acceso local al estado de las Sagas (`sagas`), una fila por pedido.
class SagaDao extends LocalDao {
  SagaDao(super.database, {super.changes});

  static const table = 'sagas';

  @override
  Set<String> get tables => const {table};

  /// Sagas cacheadas, de la más reciente a la más antigua.
  Future<List<Saga>> getAll() async {
    final rows = await database.query(
      table,
      orderBy: 'updated_at DESC, order_number',
    );
    return rows.map(Saga.fromRow).toList(growable: false);
  }

  /// Stream de todas las Sagas.
  Stream<List<Saga>> watchAll() => watch(getAll);

  /// Saga de un pedido, o `null` si no está en caché.
  Future<Saga?> findByOrderNumber(String orderNumber) async {
    final rows = await database.query(
      table,
      where: 'order_number = ?',
      whereArgs: [orderNumber],
      limit: 1,
    );
    return rows.isEmpty ? null : Saga.fromRow(rows.single);
  }

  /// Stream de la Saga de un pedido.
  Stream<Saga?> watchByOrderNumber(String orderNumber) =>
      watch(() => findByOrderNumber(orderNumber));

  /// Inserta o reemplaza [saga].
  Future<void> upsert(Saga saga) async {
    await database.insert(
      table,
      saga.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyChanged();
  }

  /// Reemplaza todas las Sagas por [sagas] en una transacción y anota
  /// [syncedAt] (o ahora) en `sync_metadata` con la clave
  /// [SyncResource.sagas].
  Future<void> replaceAll(Iterable<Saga> sagas, {DateTime? syncedAt}) async {
    final items = sagas.toList(growable: false);
    final timestamp = (syncedAt ?? DateTime.now()).toUtc();
    await database.transaction((txn) async {
      await txn.delete(table);
      final batch = txn.batch();
      for (final saga in items) {
        batch.insert(table, saga.toMap());
      }
      await batch.commit(noResult: true);
      await SyncMetadataDao.writeWithin(txn, SyncResource.sagas, timestamp);
    });
    notifyChanged(const [SyncMetadataDao.table]);
  }

  /// Vacía la caché de Sagas; devuelve cuántas filas se borraron.
  Future<int> deleteAll() async {
    final deleted = await database.delete(table);
    notifyChanged();
    return deleted;
  }
}
