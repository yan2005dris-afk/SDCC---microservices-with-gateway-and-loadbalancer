import 'dart:convert';

import 'json_helpers.dart';

/// Operación de escritura pendiente de sincronizar (`pending_operations`).
///
/// [payload] es el JSON serializado del cuerpo que se enviará al backend y
/// [idempotencyKey] la clave que evita duplicar el pedido al reintentar. La
/// semántica de la cola (reintentos, backoff) es de W4/#59: aquí solo se
/// persiste.
class PendingOperation {
  const PendingOperation({
    this.id,
    required this.type,
    required this.payload,
    required this.idempotencyKey,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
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
      );

  final int? id;
  final String type;
  final String payload;
  final String idempotencyKey;
  final DateTime createdAt;
  final int attempts;
  final String? lastError;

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
  }) =>
      PendingOperation(
        id: id ?? this.id,
        type: type,
        payload: payload,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        attempts: attempts ?? this.attempts,
        lastError: lastError ?? this.lastError,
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
      };
}
