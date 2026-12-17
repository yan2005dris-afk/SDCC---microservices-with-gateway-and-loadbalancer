import 'dart:convert';

import 'json_helpers.dart';

/// Estado persistente de una operación en la cola (`pending_operations.status`).
enum PendingOperationStatus {
  /// Se enviará en el próximo flush (o cuando llegue `next_retry_at`).
  pending('pending'),

  /// El servidor la rechazó de forma definitiva: no se reintenta sola y el
  /// usuario decide si la restaura al carrito o la descarta.
  failed('failed');

  const PendingOperationStatus(this.value);

  /// Valor guardado en la columna `status`.
  final String value;

  /// Estado de [value]; cualquier valor desconocido se trata como `pending`
  /// para no perder nunca una operación.
  static PendingOperationStatus fromValue(Object? value) =>
      value == failed.value ? failed : pending;
}

/// Operación de escritura pendiente de sincronizar (`pending_operations`).
///
/// [payload] es el JSON serializado del cuerpo que se enviará al backend y
/// [idempotencyKey] la clave que evita duplicar el pedido al reintentar.
/// [status] y [nextRetryAt] (esquema v2) guardan el rechazo definitivo y la
/// hora del próximo reintento, así sobreviven a un reinicio de la app.
class PendingOperation {
  const PendingOperation({
    this.id,
    required this.type,
    required this.payload,
    required this.idempotencyKey,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
    this.status = PendingOperationStatus.pending,
    this.nextRetryAt,
  });

  factory PendingOperation.fromRow(Map<String, Object?> row) =>
      PendingOperation(
        id: asIntOrNull(row['id']),
        type: row['type'] as String? ?? '',
        payload: row['payload'] as String? ?? '{}',
        idempotencyKey: row['idempotency_key'] as String? ?? '',
        createdAt: asDateTime(row['created_at']) ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        attempts: asInt(row['attempts']),
        lastError: row['last_error'] as String?,
        status: PendingOperationStatus.fromValue(row['status']),
        nextRetryAt: asDateTime(row['next_retry_at']),
      );

  final int? id;
  final String type;
  final String payload;
  final String idempotencyKey;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;
  final PendingOperationStatus status;
  final DateTime? nextRetryAt;

  /// ¿Rechazada definitivamente por el servidor?
  bool get isFailed => status == PendingOperationStatus.failed;

  /// ¿Se puede enviar ya? (pendiente y sin espera o con la espera cumplida).
  bool isDueAt(DateTime now) {
    if (isFailed) return false;
    final retryAt = nextRetryAt;
    return retryAt == null || !retryAt.isAfter(now);
  }

  /// Payload ya decodificado; `null` si no es JSON válido.
  Map<String, dynamic>? get payloadJson {
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  PendingOperation copyWith({
    int? id,
    int? attempts,
    String? lastError,
    PendingOperationStatus? status,
    DateTime? nextRetryAt,
  }) =>
      PendingOperation(
        id: id ?? this.id,
        type: type,
        payload: payload,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        attempts: attempts ?? this.attempts,
        lastError: lastError ?? this.lastError,
        status: status ?? this.status,
        nextRetryAt: nextRetryAt ?? this.nextRetryAt,
      );

  /// Fila para `pending_operations`; [id] se omite al insertar para que lo
  /// genere `AUTOINCREMENT`.
  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'type': type,
        'payload': payload,
        'idempotency_key': idempotencyKey,
        'created_at': dateTimeToText(createdAt),
        'attempts': attempts,
        'last_error': lastError,
        'status': status.value,
        'next_retry_at': dateTimeToText(nextRetryAt),
      };
}
