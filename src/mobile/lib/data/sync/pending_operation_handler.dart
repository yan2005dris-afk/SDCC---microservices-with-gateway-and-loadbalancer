import 'package:sdcc_mobile/data/models/pending_operation.dart';

/// Sabe enviar al backend un tipo concreto de operación de la cola.
///
/// `SyncService` es genérico: decide orden, reintentos y espera, y delega el
/// envío en el manejador cuyo [type] coincide con `PendingOperation.type`.
/// Añadir un tipo nuevo de escritura diferida es registrar otro manejador,
/// sin tocar el motor de sincronización (D12).
abstract interface class PendingOperationHandler {
  /// Valor de `pending_operations.type` que atiende este manejador.
  String get type;

  /// Envía [operation] con su misma `Idempotency-Key`.
  ///
  /// Para que el motor clasifique el resultado:
  /// - lanza [InvalidPendingOperation] si el payload no es válido;
  /// - deja escapar las `AppException` del cliente HTTP (red, 4xx, 5xx…).
  Future<void> send(PendingOperation operation);
}

/// La operación no se puede enviar tal como está guardada (payload corrupto o
/// incompleto). Es un rechazo definitivo: reintentar no lo arregla.
class InvalidPendingOperation implements Exception {
  const InvalidPendingOperation(this.message);

  final String message;

  @override
  String toString() => 'InvalidPendingOperation: $message';
}
