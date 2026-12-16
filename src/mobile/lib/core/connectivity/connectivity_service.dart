import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:sdcc_mobile/core/config/app_config.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';

/// Sonda que responde si el backend está disponible.
typedef BackendProbe = Future<bool> Function();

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
/// Es inyectable ([DeviceNetworkSource], [BackendProbe], timeout) para probarla
/// sin red real. El reintento con backoff y la sincronización al reconectar son
/// responsabilidad de `SyncService` (W4), no de este servicio.
class DefaultConnectivityService implements ConnectivityService {
  DefaultConnectivityService({
    DeviceNetworkSource? networkSource,
    BackendProbe? backendProbe,
    this.probeTimeout = const Duration(seconds: 2),
    ConnectionStatus initialStatus = ConnectionStatus.backendUnavailable,
  })  : _networkSource = networkSource ?? ConnectivityPlusNetworkSource(),
        _backendProbe = backendProbe ?? _probeHealthEndpoint,
        _status = initialStatus {
    _networkSubscription = _networkSource.onNetworkChanged.listen((hasNetwork) {
      if (hasNetwork) {
        unawaited(checkNow());
      } else {
        _publish(ConnectionStatus.offlineDevice);
      }
    });
  }

  final DeviceNetworkSource _networkSource;
  final BackendProbe _backendProbe;

  /// Tiempo máximo que se espera al probe del backend.
  final Duration probeTimeout;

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
      _status = status;
      if (!_statusController.isClosed) {
        _statusController.add(status);
      }
    }
    return _status;
  }

  /// Libera la suscripción y el stream. Llamar al cerrar la app o en tests.
  Future<void> dispose() async {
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
