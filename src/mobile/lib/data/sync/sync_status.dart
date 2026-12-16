/// Estado observable de la sincronización de la cola de pendientes.
///
/// Lo publica `SyncService` y lo consume la UI (contador de pendientes y botón
/// «Sincronizar ahora» del perfil). Es inmutable: cada cambio genera una
/// instancia nueva.
class SyncStatus {
  const SyncStatus({
    this.pending = 0,
    this.failed = 0,
    this.syncing = false,
    this.retryIn,
    this.lastError,
  });

  /// Operaciones que siguen en la cola local.
  final int pending;

  /// Operaciones rechazadas de forma definitiva por el servidor en esta
  /// ejecución de la app (no se reintentan automáticamente).
  final int failed;

  /// Hay un flush en curso.
  final bool syncing;

  /// Espera del próximo reintento cuando el último fallo fue reintentable
  /// (red, timeout o 5xx).
  final Duration? retryIn;

  /// Último error visto, reintentable o definitivo.
  final String? lastError;

  @override
  String toString() =>
      'SyncStatus(pending: $pending, failed: $failed, syncing: $syncing, '
      'retryIn: $retryIn, lastError: $lastError)';
}
