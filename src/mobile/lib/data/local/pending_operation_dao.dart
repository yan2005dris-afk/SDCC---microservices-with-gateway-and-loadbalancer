import 'package:sqflite/sqflite.dart';

import '../models/pending_operation.dart';
import 'local_dao.dart';

/// Acceso local a la cola de escrituras pendientes (`pending_operations`).
///
/// Solo persiste la cola: el envío, el backoff y el descarte por rechazo son de
/// `SyncService` (W4/#59). [enqueue] es idempotente por `idempotency_key`.
class PendingOperationDao extends LocalDao {
  PendingOperationDao(super.database, {super.changes});

  static const table = 'pending_operations';

  @override
  Set<String> get tables => const {table};

  /// Guarda [operation] o devuelve la id de la ya existente con la misma
  /// clave de idempotencia.
  Future<int> enqueue(PendingOperation operation) async {
    await database.insert(
      table,
      operation.toMap(),
      conflictAlgorithm: ConflictAlgorithm.ignore,
    );
    final stored = await findByIdempotencyKey(operation.idempotencyKey);
    notifyChanged();
    return stored!.id!;
  }

  /// Operaciones pendientes en orden FIFO (creación y luego id).
  Future<List<PendingOperation>> listPending() async {
    final rows = await database.query(
      table,
      orderBy: 'created_at, id',
    );
    return rows.map(PendingOperation.fromRow).toList(growable: false);
  }

  /// Stream de la cola pendiente.
  Stream<List<PendingOperation>> watchPending() => watch(listPending);

  /// Operación con [idempotencyKey], o `null` si no existe.
  Future<PendingOperation?> findByIdempotencyKey(String idempotencyKey) async {
    final rows = await database.query(
      table,
      where: 'idempotency_key = ?',
      whereArgs: [idempotencyKey],
      limit: 1,
    );
    return rows.isEmpty ? null : PendingOperation.fromRow(rows.single);
  }

  /// Operación por id, o `null` si no existe.
  Future<PendingOperation?> findById(int id) async {
    final rows = await database.query(
      table,
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : PendingOperation.fromRow(rows.single);
  }

  /// Suma un intento a la operación [id] y guarda [error] (si hubo).
  Future<void> markAttempt(int id, {String? error}) async {
    await database.rawUpdate(
      'UPDATE $table SET attempts = attempts + 1, last_error = ? WHERE id = ?',
      [error, id],
    );
    notifyChanged();
  }

  /// Elimina la operación [id] (enviada con éxito o descartada).
  Future<void> delete(int id) async {
    await database.delete(table, where: 'id = ?', whereArgs: [id]);
    notifyChanged();
  }

  /// Cuántas operaciones hay pendientes.
  Future<int> count() async {
    final rows =
        await database.rawQuery('SELECT COUNT(*) AS total FROM $table');
    return (rows.single['total'] as int?) ?? 0;
  }

  /// Vacía la cola (por ejemplo, al cerrar sesión).
  Future<void> clear() async {
    await database.delete(table);
    notifyChanged();
  }
}
