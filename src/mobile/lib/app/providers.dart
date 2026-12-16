import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/network/api_client.dart';
import 'package:sdcc_mobile/core/network/unauthorized_interceptor.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';

/// Servicios compartidos de la app. Las features los consumen desde aquí y los
/// tests los sustituyen con `overrideWithValue`.

/// Base de datos SQLite local (una sola conexión por proceso).
final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase();
  ref.onDispose(database.close);
  return database;
});

/// Token de sesión en almacenamiento seguro (nunca en SQLite ni en logs).
final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

/// Evento de sesión expirada publicado por el interceptor de 401.
final sessionExpiryProvider = Provider<SessionExpiryNotifier>((ref) {
  final notifier = SessionExpiryNotifier();
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// Cliente HTTP compartido contra el Gateway.
final dioProvider = Provider<Dio>((ref) {
  return createApiClient(
    tokenStore: ref.watch(tokenStoreProvider),
    onUnauthorized: () => ref.read(sessionExpiryProvider).notifyExpired(),
  );
});
