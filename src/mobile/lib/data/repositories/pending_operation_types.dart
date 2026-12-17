/// Tipos de escritura diferida guardados en `pending_operations`.
///
/// El valor de [type] es el que persiste la cola; `SyncService` lo usa para
/// saber cómo reenviar cada operación.
abstract final class PendingOperationType {
  /// Creación de un pedido (`POST /api/orders`).
  static const createOrder = 'CREATE_ORDER';
}

/// Claves de metadatos locales dentro del `payload` de una operación.
abstract final class PendingOperationPayload {
  /// Checkout que originó la operación (agrupa líneas del mismo carrito).
  static const checkoutId = 'checkoutId';
}
