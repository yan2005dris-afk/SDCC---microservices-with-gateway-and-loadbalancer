import 'package:sqflite/sqflite.dart';

import '../models/json_helpers.dart';
import 'local_dao.dart';

/// Recursos cuyo estado de sincronización se guarda en `sync_metadata`.
///
/// La clave es el nombre del recurso visible para la UI; el valor es la última
/// vez que se refrescó desde el backend (ISO-8601 UTC).
abstract final class SyncResource {
  static const products = 'products';
  static const orders = 'orders';
  static const sagas = 'sagas';
}

/// Acceso a `sync_metadata`: última actualización por recurso.
///
/// El valor se guarda como texto ISO-8601 UTC y se lee normalizado a UTC.
/// Los DAOs de datos escriben la misma clave dentro de su transacción de
/// `replaceAll` (ver [writeWithin]).
class SyncMetadataDao extends LocalDao {
  SyncMetadataDao(super.database, {super.changes});

  static const table = 'sync_metadata';

  @override
  Set<String> get tables => const {table};

  /// Última actualización conocida de [resource], o `null` si nunca se
  /// sincronizó.
  Future<DateTime?> lastUpdatedAt(String resource) async {
    final rows = await database.query(
      table,
      columns: const ['value'],
      where: 'key = ?',
      whereArgs: [resource],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return asDateTime(rows.single['value']);
  }

  /// Todas las claves guardadas, normalizadas a UTC.
  Future<Map<String, DateTime>> readAll() async {
    final rows = await database.query(table);
    final result = <String, DateTime>{};
    for (final row in rows) {
      final key = row['key'] as String?;
      final value = asDateTime(row['value']);
      if (key != null && value != null) {
        result[key] = value;
      }
    }
    return result;
  }

  /// Guarda [value] como última actualización de [resource].
  Future<void> setLastUpdatedAt(String resource, DateTime value) async {
    await writeWithin(database, resource, value);
    notifyChanged();
  }

  /// Stream de la última actualización de [resource].
  Stream<DateTime?> watchLastUpdatedAt(String resource) =>
      watch(() => lastUpdatedAt(resource));

  /// Borra la marca de [resource] (por ejemplo, al cerrar sesión).
  Future<void> clear(String resource) async {
    await database.delete(table, where: 'key = ?', whereArgs: [resource]);
    notifyChanged();
  }

  /// Borra todas las marcas (logout: no quedan datos de otro usuario).
  Future<void> clearAll() async {
    await database.delete(table);
    notifyChanged();
  }

  /// Escribe la marca de sincronización dentro de [executor] (una transacción
  /// o la conexión) para que la fecha y los datos sean atómicos.
  static Future<void> writeWithin(
    DatabaseExecutor executor,
    String resource,
    DateTime value,
  ) =>
      executor.insert(
        table,
        {
          'key': resource,
          'value': value.toUtc().toIso8601String(),
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
}
