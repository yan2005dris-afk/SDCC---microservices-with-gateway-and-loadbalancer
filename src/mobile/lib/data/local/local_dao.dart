import 'package:sqflite/sqflite.dart';

import 'database_changes.dart';

/// Base común de los DAOs locales.
///
/// Recibe la conexión ya abierta (normalmente `AppDatabase.database`) para
/// poder probarse con `sqflite_common_ffi` y comparte el notificador que
/// alimenta las consultas `watch`.
abstract class LocalDao {
  LocalDao(this.database, {DatabaseChanges? changes})
      : changes = changes ?? DatabaseChanges.shared;

  final Database database;
  final DatabaseChanges changes;

  /// Tablas cuyos cambios observa (y notifica) este DAO.
  Set<String> get tables;

  /// Stream que emite [read] ahora y tras cada cambio de [tables].
  Stream<T> watch<T>(Future<T> Function() read) =>
      changes.watchQuery(tables: tables, read: read);

  /// Avisa a los observadores de que las tablas de este DAO (y [extra])
  /// cambiaron.
  void notifyChanged([Iterable<String> extra = const []]) =>
      changes.notify({...tables, ...extra});
}
