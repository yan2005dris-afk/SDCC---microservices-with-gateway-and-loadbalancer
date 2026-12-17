import 'dart:async';

import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';

import 'pending_operation_handler.dart';
import 'sync_service.dart';

/// Nombre de la tarea de WorkManager que vacía la cola.
const backgroundSyncTask = 'sdcc.pendingSync';

/// Programa la sincronización de la cola fuera de la app (D13).
///
/// La implementación real usa WorkManager; en tests y en plataformas sin
/// soporte se usa [NoopBackgroundSyncScheduler].
abstract interface class BackgroundSyncScheduler {
  /// Tarea periódica (cada ~15 min, con red) mientras la app esté instalada.
  Future<void> schedulePeriodic();

  /// Tarea única lo antes posible con red; se pide al pasar a segundo plano
  /// con pedidos en cola.
  Future<void> scheduleSoon();
}

/// Programador que no hace nada.
class NoopBackgroundSyncScheduler implements BackgroundSyncScheduler {
  const NoopBackgroundSyncScheduler();

  @override
  Future<void> schedulePeriodic() async {}

  @override
  Future<void> scheduleSoon() async {}
}

/// Vacía la cola desde el aislado de WorkManager, con la app cerrada.
///
/// Usa su propia base, su propio cliente HTTP y el token guardado: no comparte
/// nada en memoria con la app. Reutiliza el mismo [SyncService] (mismos
/// manejadores, misma `Idempotency-Key`), así que si la app también envía la
/// misma operación a la vez el backend responde con el replay y no duplica.
///
/// Nunca espera dentro de la tarea: envía lo que ya toca y, ante el primer
/// fallo transitorio, deja `next_retry_at` y termina. WorkManager vuelve a
/// lanzarla en la siguiente ventana con red.
class BackgroundSyncRunner {
  BackgroundSyncRunner({
    required this._database,
    required this._tokenStore,
    required this._handlers,
    this._logger = const SilentLogger(),
  });

  final AppDatabase _database;
  final TokenStore _tokenStore;
  final List<PendingOperationHandler> _handlers;
  final AppLogger _logger;

  /// Ejecuta una pasada. `true` = tarea terminada (aunque queden pendientes
  /// para más tarde); `false` = fallo inesperado, WorkManager la reintenta.
  Future<bool> run() async {
    final token = await _tokenStore.read();
    if (token == null || token.isEmpty) {
      // Sin sesión no hay nada que enviar: el logout ya vació la cola.
      _logger.log('sync.background.skipped', fields: {'reason': 'no_session'});
      return true;
    }
    final dao = PendingOperationDao(await _database.database);
    final queued = (await dao.listPending()).where((op) => !op.isFailed);
    if (queued.isEmpty) return true;

    final connectivity = _BackgroundConnectivity();
    final service = SyncService(
      pendingOperations: dao,
      connectivity: connectivity,
      handlers: _handlers,
      logger: _logger,
      // En segundo plano no se espera: se corta la pasada y se reprograma.
      delay: (_) async => connectivity.stop(),
    );
    try {
      await service.syncNow(retryFailed: false);
    } finally {
      await service.dispose();
      await connectivity.dispose();
    }
    _logger.log(
      'sync.background.done',
      fields: {
        'remaining': (await dao.listPending())
            .where((op) => !op.isFailed)
            .length,
      },
    );
    return true;
  }
}

/// Conectividad del aislado de fondo.
///
/// WorkManager solo lanza la tarea con red (`NetworkType.connected`), así que
/// se parte de `online`; el primer fallo transitorio la pasa a `offline` para
/// que el motor termine en vez de esperar el backoff.
class _BackgroundConnectivity implements ConnectivityService {
  ConnectionStatus _current = ConnectionStatus.online;
  final _changes = StreamController<ConnectionStatus>.broadcast();

  void stop() => _current = ConnectionStatus.backendUnavailable;

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _changes.stream;

  @override
  Future<ConnectionStatus> checkNow() async => _current;

  Future<void> dispose() => _changes.close();
}
