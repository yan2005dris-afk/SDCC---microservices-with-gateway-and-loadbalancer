import 'package:sqflite/sqflite.dart';

import '../models/json_helpers.dart';
import '../models/pending_operation.dart';
import 'local_dao.dart';

/// Acceso local a la cola de escrituras pendientes (`pending_operations`).
///
/// Solo persiste la cola y su estado (`status`, `next_retry_at`): cuándo
/// enviar, reintentar o marcar rechazada lo decide `SyncService` (W4/#59).
/// [enqueue] es idempotente por `idempotency_key`.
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
    final rows = await database.query(table, orderBy: 'created_at, id');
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

  /// ¿Queda en la cola alguna operación del checkout [checkoutId]?
  Future<bool> hasCheckout(String checkoutId) async {
    for (final operation in await listPending()) {
      // Misma clave que `PendingOperationPayload.checkoutId`.
      if (operation.payloadJson?['checkoutId'] == checkoutId) return true;
    }
    return false;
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

  /// Fallo transitorio: suma un intento, guarda [error] y programa el próximo
  /// reintento para [nextRetryAt]. La operación sigue `pending`.
  Future<void> markRetry(
    int id, {
    required String error,
    required DateTime nextRetryAt,
  }) async {
    await database.rawUpdate(
      'UPDATE $table SET attempts = attempts + 1, last_error = ?, '
      'next_retry_at = ?, status = ? WHERE id = ?',
      [
        error,
        dateTimeToText(nextRetryAt),
        PendingOperationStatus.pending.value,
        id,
      ],
    );
    notifyChanged();
  }

  /// Rechazo definitivo: suma un intento, guarda [error] y la marca `failed`.
  /// Deja de reintentarse sola hasta que el usuario decida.
  Future<void> markFailed(int id, {required String error}) async {
    await database.rawUpdate(
      'UPDATE $table SET attempts = attempts + 1, last_error = ?, '
      'next_retry_at = NULL, status = ? WHERE id = ?',
      [error, PendingOperationStatus.failed.value, id],
    );
    notifyChanged();
  }

  /// Devuelve las rechazadas a `pending` y quita las esperas programadas.
  /// La usa el flush manual («Sincronizar ahora»).
  Future<void> resetForManualRetry() async {
    await database.update(table, {
      'status': PendingOperationStatus.pending.value,
      'next_retry_at': null,
    });
    notifyChanged();
  }

  /// Elimina la operación [id] (enviada con éxito o descartada).
  Future<void> delete(int id) async {
    await database.delete(table, where: 'id = ?', whereArgs: [id]);
    notifyChanged();
  }

  /// Cuántas operaciones hay pendientes.
  Future<int> count() async {
    final rows = await database.rawQuery(
      'SELECT COUNT(*) AS total FROM $table',
    );
    return (rows.single['total'] as int?) ?? 0;
  }

  /// Vacía la cola (por ejemplo, al cerrar sesión).
  Future<void> clear() async {
    await database.delete(table);
    notifyChanged();
  }
}
