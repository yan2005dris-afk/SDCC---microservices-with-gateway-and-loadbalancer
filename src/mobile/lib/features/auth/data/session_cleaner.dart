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
    required TokenStore tokenStore,
    required AppDatabase database,
    required SessionPreferences preferences,
  }) : _tokenStore = tokenStore,
       _database = database,
       _preferences = preferences;

  final TokenStore _tokenStore;
  final AppDatabase _database;
  final SessionPreferences _preferences;

  @override
  Future<void> clear() async {
    await _tokenStore.clear();
    await _preferences.clear();
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final db = await _database.database;
    await db.transaction((txn) async {
      for (final table in AppDatabase.dataTableNames) {
        await txn.delete(table);
      }
    });
  }
}
