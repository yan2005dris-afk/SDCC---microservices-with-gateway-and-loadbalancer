import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'session_preferences.dart';

/// Limpieza completa del estado local al cerrar sesión (RF12).
abstract interface class SessionCleaner {
  Future<void> clear();
}

/// Borra el token seguro, las preferencias locales y todas las tablas de SQLite.
class LocalSessionCleaner implements SessionCleaner {
  LocalSessionCleaner({
    required this.tokenStore,
    required this.database,
    required this.preferences,
  });

  final TokenStore tokenStore;
  final AppDatabase database;
  final SessionPreferences preferences;

  @override
  Future<void> clear() async {
    await tokenStore.clear();
    await preferences.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final db = await database.database;
    await db.transaction((txn) async {
      for (final table in AppDatabase.dataTableNames) {
        await txn.delete(table);
      }
    });
  }
}
