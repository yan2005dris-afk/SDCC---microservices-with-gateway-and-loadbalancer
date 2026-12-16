import 'package:sqflite/sqflite.dart';

import '../models/json_helpers.dart';
import '../models/order.dart';
import '../models/order_item.dart';
import 'local_dao.dart';
import 'sync_metadata_dao.dart';

/// Acceso local a pedidos (`orders`) y sus líneas (`order_items`).
///
/// Cabecera y líneas se escriben siempre en la misma transacción: un pedido
/// nunca queda a medias. `replaceAll` refresca el historial completo y anota
/// la fecha en `sync_metadata`.
class OrderDao extends LocalDao {
  OrderDao(super.database, {super.changes});

  static const ordersTable = 'orders';
  static const itemsTable = 'order_items';

  @override
  Set<String> get tables => const {ordersTable, itemsTable};

  /// Pedidos con sus líneas, del más reciente al más antiguo.
  Future<List<Order>> getAll() async {
    final orderRows = await database.query(
      ordersTable,
      orderBy: 'created_at DESC, id DESC',
    );
    if (orderRows.isEmpty) return const [];
    final itemsByOrder = await _itemsByOrder();
    return [
      for (final row in orderRows)
        Order.fromRow(row).copyWith(
          items: itemsByOrder[asInt(row['id'])] ?? const [],
        ),
    ];
  }

  /// Stream del historial completo.
  Stream<List<Order>> watchAll() => watch(getAll);

  /// Pedido por id (con líneas), o `null` si no está en caché.
  Future<Order?> findById(int id) async {
    final rows = await database.query(
      ordersTable,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final itemRows = await database.query(
      itemsTable,
      where: 'order_id = ?',
      whereArgs: [id],
      orderBy: 'id',
    );
    return Order.fromRow(rows.single).copyWith(
      items: itemRows.map(OrderItem.fromRow).toList(growable: false),
    );
  }

  /// Stream de un pedido por id.
  Stream<Order?> watchById(int id) => watch(() => findById(id));

  /// Pedido por número (la ruta de detalle de la app usa este campo).
  Future<Order?> findByOrderNumber(String orderNumber) async {
    final rows = await database.query(
      ordersTable,
      where: 'order_number = ?',
      whereArgs: [orderNumber],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final order = Order.fromRow(rows.single);
    return findById(order.id);
  }

  /// Stream de un pedido por número.
  Stream<Order?> watchByOrderNumber(String orderNumber) =>
      watch(() => findByOrderNumber(orderNumber));

  /// Inserta o reemplaza [order] con sus líneas en una transacción.
  Future<void> upsert(Order order) async {
    await database.transaction((txn) async {
      await txn.insert(
        ordersTable,
        order.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.delete(
        itemsTable,
        where: 'order_id = ?',
        whereArgs: [order.id],
      );
      final batch = txn.batch();
      for (final item in order.items) {
        batch.insert(itemsTable, item.toMap(orderId: order.id));
      }
      await batch.commit(noResult: true);
    });
    notifyChanged();
  }

  /// Reemplaza todo el historial por [orders] en una transacción.
  ///
  /// Al terminar anota [syncedAt] (o ahora) en `sync_metadata` con la clave
  /// [SyncResource.orders].
  Future<void> replaceAll(Iterable<Order> orders, {DateTime? syncedAt}) async {
    final items = orders.toList(growable: false);
    final timestamp = (syncedAt ?? DateTime.now()).toUtc();
    await database.transaction((txn) async {
      await txn.delete(itemsTable);
      await txn.delete(ordersTable);
      for (final order in items) {
        await txn.insert(ordersTable, order.toMap());
        for (final item in order.items) {
          await txn.insert(itemsTable, item.toMap(orderId: order.id));
        }
      }
      await SyncMetadataDao.writeWithin(txn, SyncResource.orders, timestamp);
    });
    notifyChanged(const [SyncMetadataDao.table]);
  }

  /// Vacía pedidos y líneas; devuelve cuántos pedidos se borraron.
  Future<int> deleteAll() async {
    final deleted = await database.transaction((txn) async {
      await txn.delete(itemsTable);
      return txn.delete(ordersTable);
    });
    notifyChanged();
    return deleted;
  }

  /// Líneas agrupadas por pedido en una sola consulta.
  Future<Map<int, List<OrderItem>>> _itemsByOrder() async {
    final rows = await database.query(itemsTable, orderBy: 'order_id, id');
    final grouped = <int, List<OrderItem>>{};
    for (final row in rows) {
      final orderId = asIntOrNull(row['order_id']);
      if (orderId == null) continue;
      grouped.putIfAbsent(orderId, () => []).add(OrderItem.fromRow(row));
    }
    return grouped;
  }
}
