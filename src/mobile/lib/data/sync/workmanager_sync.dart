import 'package:flutter/widgets.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/core/network/api_client.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/create_order_handler.dart';
import 'package:workmanager/workmanager.dart';

import 'background_sync.dart';

/// Punto de entrada del aislado de WorkManager (se ejecuta sin la UI).
///
/// Construye sus propias dependencias: base de datos, token guardado y
/// cliente HTTP. Solo atiende [backgroundSyncTask].
@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  Workmanager().executeTask((task, _) async {
    if (task != backgroundSyncTask) return true;
    WidgetsFlutterBinding.ensureInitialized();
    final logger = JsonLineLogger();
    final database = AppDatabase();
    final tokenStore = SecureTokenStore();
    try {
      return await BackgroundSyncRunner(
        database: database,
        tokenStore: tokenStore,
        handlers: [
          CreateOrderHandler(
            DioOrderApi(createApiClient(tokenStore: tokenStore)),
          ),
        ],
        logger: logger,
      ).run();
    } on Object catch (error) {
      logger.log(
        'sync.background.error',
        level: LogLevel.error,
        fields: {'error': error.runtimeType.toString()},
      );
      return false;
    } finally {
      await database.close();
    }
  });
}

/// [BackgroundSyncScheduler] sobre WorkManager (Android).
class WorkmanagerSyncScheduler implements BackgroundSyncScheduler {
  WorkmanagerSyncScheduler({this._logger = const SilentLogger()});

  final AppLogger _logger;
  bool _ready = false;

  static const _periodicName = 'sdcc-pending-sync-periodic';
  static const _oneOffName = 'sdcc-pending-sync-soon';

  static final _constraints = Constraints(networkType: NetworkType.connected);

  /// Registra el dispatcher. Si la plataforma no lo soporta la app sigue
  /// funcionando: solo se pierde la sincronización con la app cerrada.
  Future<void> initialize() async {
    try {
      await Workmanager().initialize(backgroundSyncDispatcher);
      _ready = true;
    } on Object catch (error) {
      _logError('initialize', error);
    }
  }

  @override
  Future<void> schedulePeriodic() async {
    if (!_ready) return;
    try {
      await Workmanager().registerPeriodicTask(
        _periodicName,
        backgroundSyncTask,
        frequency: const Duration(minutes: 15),
        constraints: _constraints,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      );
    } on Object catch (error) {
      _logError('periodic', error);
    }
  }

  @override
  Future<void> scheduleSoon() async {
    if (!_ready) return;
    try {
      await Workmanager().registerOneOffTask(
        _oneOffName,
        backgroundSyncTask,
        constraints: _constraints,
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(seconds: 30),
      );
    } on Object catch (error) {
      _logError('one_off', error);
    }
  }

  void _logError(String step, Object error) => _logger.log(
    'sync.background.schedule_failed',
    level: LogLevel.warning,
    fields: {'step': step, 'error': error.runtimeType.toString()},
  );
}
