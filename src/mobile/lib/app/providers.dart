import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/connectivity/connectivity_service.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/core/network/api_client.dart';
import 'package:sdcc_mobile/core/network/unauthorized_interceptor.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';
import 'package:sdcc_mobile/data/sync/background_sync.dart';

/// Servicios compartidos de la app. Las features los consumen desde aquí y los
/// tests los sustituyen con `overrideWithValue`.

/// Log estructurado (una línea JSON por evento, sin datos sensibles).
final appLoggerProvider = Provider<AppLogger>((ref) => JsonLineLogger());

/// Programa la sincronización con la app cerrada. Por defecto no hace nada;
/// `main.dart` lo sustituye por WorkManager en Android (D13).
final backgroundSyncSchedulerProvider = Provider<BackgroundSyncScheduler>(
  (ref) => const NoopBackgroundSyncScheduler(),
);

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

/// Conectividad única de la app (red del dispositivo + backend).
///
/// Todas las features y la sincronización la comparten, así nunca muestran
/// estados contradictorios. Los tests la sustituyen con un doble.
final appConnectivityProvider = Provider<DefaultConnectivityService>((ref) {
  final service = DefaultConnectivityService(
    logger: ref.watch(appLoggerProvider),
  );
  ref.onDispose(() => unawaited(service.dispose()));
  return service;
});

/// Vista de solo lectura de [appConnectivityProvider] para las features.
final connectivityProvider = Provider<ConnectivityService>(
  (ref) => ref.watch(appConnectivityProvider),
);

/// Señal pasiva que alimenta el interceptor HTTP.
final reachabilitySignalProvider = Provider<ReachabilitySignal>(
  (ref) => ref.watch(appConnectivityProvider),
);

/// Cliente HTTP compartido contra el Gateway.
final dioProvider = Provider<Dio>((ref) {
  return createApiClient(
    tokenStore: ref.watch(tokenStoreProvider),
    onUnauthorized: () => ref.read(sessionExpiryProvider).notifyExpired(),
    reachability: ref.watch(reachabilitySignalProvider),
  );
});
