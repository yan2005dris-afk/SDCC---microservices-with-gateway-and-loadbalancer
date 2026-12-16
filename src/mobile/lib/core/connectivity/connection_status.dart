/// Estado de conectividad de la app.
///
/// Distingue tres situaciones que la UI muestra de forma diferente:
enum ConnectionStatus {
  /// Hay red en el dispositivo y el backend responde.
  online,

  /// El dispositivo no tiene red (modo avión, sin datos, sin wifi).
  offlineDevice,

  /// Hay red, pero el backend no responde (caído o inaccesible).
  backendUnavailable,
}

/// Servicio de conectividad compartido por las features.
abstract class ConnectivityService {
  /// Último estado conocido (no hace comprobaciones).
  ConnectionStatus get current;

  /// Emite cada vez que cambia el estado.
  Stream<ConnectionStatus> get changes;

  /// Fuerza una comprobación red + backend y devuelve el estado resultante.
  Future<ConnectionStatus> checkNow();
}
