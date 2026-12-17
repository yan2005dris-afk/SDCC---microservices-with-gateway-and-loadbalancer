import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:sdcc_mobile/core/config/app_config.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';

/// Sonda que responde si el backend está disponible.
typedef BackendProbe = Future<bool> Function();

/// Espera antes del reintento [attempt] del probe mientras el backend no
/// responde: 2, 4, 8… hasta 30 s, con un ±20 % de azar para no sincronizar
/// a todos los clientes contra el Gateway.
typedef ProbeRetryDelay = Duration Function(int attempt);

final Random _jitter = Random();

/// Política por defecto de [ProbeRetryDelay].
Duration defaultProbeRetryDelay(int attempt) {
  final exponent = (attempt - 1).clamp(0, 4);
  final seconds = min(30, 2 * (1 << exponent));
  final factor = 0.8 + _jitter.nextDouble() * 0.4;
  return Duration(milliseconds: (seconds * 1000 * factor).round());
}

/// Red del dispositivo, abstraída para poder simularla en tests.
abstract class DeviceNetworkSource {
  /// ¿Hay alguna interfaz de red utilizable ahora mismo?
  Future<bool> hasNetwork();

  /// Emite cada cambio de red del dispositivo.
  Stream<bool> get onNetworkChanged;
}

/// Implementación real sobre `connectivity_plus`.
class ConnectivityPlusNetworkSource implements DeviceNetworkSource {
  ConnectivityPlusNetworkSource({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  @override
  Future<bool> hasNetwork() async =>
      _hasNetwork(await _connectivity.checkConnectivity());

  @override
  Stream<bool> get onNetworkChanged =>
      _connectivity.onConnectivityChanged.map(_hasNetwork).distinct();
}

/// Implementación de [ConnectivityService] que combina la red del dispositivo
/// con un probe HTTP al backend.
///
/// Es la **única** fuente de conectividad de la app (provider global en
/// `app/providers.dart`) y combina dos señales:
///
/// - **Activa:** el probe `GET /actuator/health`, al cambiar la red, al pedir
///   [checkNow] y, mientras el backend no responda con red disponible, en
///   reintentos con backoff ([retryDelay]). Así un primer probe lanzado antes
///   de que la red sea utilizable no deja el estado trabado.
/// - **Pasiva:** el interceptor HTTP informa de cada respuesta del backend
///   ([reportReachable]) o de cada fallo de red/5xx ([reportUnreachable]).
///
/// Es inyectable ([DeviceNetworkSource], [BackendProbe], timeout, backoff)
/// para probarla sin red real.
class DefaultConnectivityService
    implements ConnectivityService, ReachabilitySignal {
  DefaultConnectivityService({
    DeviceNetworkSource? networkSource,
    BackendProbe? backendProbe,
    this.probeTimeout = const Duration(seconds: 2),
    ConnectionStatus initialStatus = ConnectionStatus.backendUnavailable,
    ProbeRetryDelay? retryDelay,
    this.autoRetry = true,
    this._logger = const SilentLogger(),
  }) : _networkSource = networkSource ?? ConnectivityPlusNetworkSource(),
       _backendProbe = backendProbe ?? _probeHealthEndpoint,
       _retryDelay = retryDelay ?? defaultProbeRetryDelay,
       _status = initialStatus {
    _networkSubscription = _networkSource.onNetworkChanged.listen(
      (hasNetwork) {
        if (hasNetwork) {
          unawaited(checkNow());
        } else {
          _publish(ConnectionStatus.offlineDevice);
        }
      },
      onError: (Object _) {
        // Sin canal de plataforma (tests) o error del plugin: se mantiene el
        // último estado y el probe sigue siendo la fuente de verdad.
      },
    );
  }

  final DeviceNetworkSource _networkSource;
  final BackendProbe _backendProbe;
  final AppLogger _logger;

  final ProbeRetryDelay _retryDelay;

  /// Tiempo máximo que se espera al probe del backend.
  final Duration probeTimeout;

  /// Reprobar solo mientras el backend no responda (desactivable en tests).
  final bool autoRetry;

  Timer? _retryTimer;
  int _retryAttempt = 0;
  bool _disposed = false;

  final _statusController = StreamController<ConnectionStatus>.broadcast();
  late final StreamSubscription<bool> _networkSubscription;
  ConnectionStatus _status;
  Future<ConnectionStatus>? _inFlight;

  @override
  ConnectionStatus get current => _status;

  @override
  Stream<ConnectionStatus> get changes => _statusController.stream;

  @override
  Future<ConnectionStatus> checkNow() {
    // Coalesce comprobaciones concurrentes para no lanzar probes en paralelo.
    return _inFlight ??= _runCheck().whenComplete(() => _inFlight = null);
  }

  @override
  void reportReachable() {
    // Cualquier respuesta HTTP del backend prueba que es alcanzable.
    _publish(ConnectionStatus.online);
  }

  @override
  void reportUnreachable() {
    // Un fallo aislado no basta: se confirma con un probe (histéresis).
    if (_status == ConnectionStatus.online) unawaited(checkNow());
  }

  Future<ConnectionStatus> _runCheck() async {
    final hasNetwork = await _networkSource.hasNetwork();
    if (!hasNetwork) {
      return _publish(ConnectionStatus.offlineDevice);
    }
    final backendUp = await _probeSafely();
    return _publish(
      backendUp ? ConnectionStatus.online : ConnectionStatus.backendUnavailable,
    );
  }

  /// Programa (o cancela) el siguiente probe según el estado publicado.
  void _scheduleRetry() {
    if (_disposed || !autoRetry) return;
    if (_status != ConnectionStatus.backendUnavailable) {
      _retryTimer?.cancel();
      _retryTimer = null;
      _retryAttempt = 0;
      return;
    }
    if (_retryTimer?.isActive ?? false) return;
    _retryAttempt++;
    _retryTimer = Timer(_retryDelay(_retryAttempt), () {
      _retryTimer = null;
      unawaited(checkNow());
    });
  }

  Future<bool> _probeSafely() async {
    try {
      return await _backendProbe().timeout(probeTimeout);
    } on Exception {
      // Timeout o error del probe: el backend no está disponible.
      return false;
    }
  }

  ConnectionStatus _publish(ConnectionStatus status) {
    if (status != _status) {
      _logger.log(
        'connectivity.changed',
        level: status == ConnectionStatus.online
            ? LogLevel.info
            : LogLevel.warning,
        fields: {'from': _status, 'to': status},
      );
      _status = status;
      if (!_statusController.isClosed) {
        _statusController.add(status);
      }
    }
    _scheduleRetry();
    return _status;
  }

  /// Libera la suscripción y el stream. Llamar al cerrar la app o en tests.
  Future<void> dispose() async {
    _disposed = true;
    _retryTimer?.cancel();
    await _networkSubscription.cancel();
    await _statusController.close();
  }

  /// Probe real: `GET {API}/actuator/health` con timeout de 2 s.
  static Future<bool> _probeHealthEndpoint() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    try {
      final request = await client.getUrl(
        Uri.parse('${AppConfig.apiBaseUrl}/actuator/health'),
      );
      final response = await request.close();
      await response.drain<void>();
      return response.statusCode >= 200 && response.statusCode < 300;
    } finally {
      client.close(force: true);
    }
  }
}
