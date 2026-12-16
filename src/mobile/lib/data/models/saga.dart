import 'json_helpers.dart';

/// Estado persistido de la Saga de un pedido
/// (`GET /api/orders/{orderNumber}/saga`).
///
/// La API también devuelve `createdAt`, pero el esquema local solo guarda
/// [updatedAt]; se descarta al cachear.
class Saga {
  const Saga({
    required this.orderNumber,
    required this.status,
    this.currentStep,
    this.correlationId,
    this.failureReason,
    this.terminal = false,
    this.updatedAt,
  });

  factory Saga.fromJson(Map<String, dynamic> json) => Saga(
        orderNumber: json['orderNumber'] as String? ?? '',
        status: json['status'] as String? ?? '',
        currentStep: json['currentStep'] as String?,
        correlationId: json['correlationId'] as String?,
        failureReason: json['failureReason'] as String?,
        terminal: asBool(json['terminal']),
        updatedAt: asDateTime(json['updatedAt']),
      );

  factory Saga.fromRow(Map<String, Object?> row) => Saga(
        orderNumber: row['order_number'] as String? ?? '',
        status: row['status'] as String? ?? '',
        currentStep: row['current_step'] as String?,
        correlationId: row['correlation_id'] as String?,
        failureReason: row['failure_reason'] as String?,
        terminal: asBool(row['terminal']),
        updatedAt: asDateTime(row['updated_at']),
      );

  final String orderNumber;
  final String status;
  final String? currentStep;
  final String? correlationId;
  final String? failureReason;
  final bool terminal;
  final DateTime? updatedAt;

  /// Fila para la tabla local `sagas` (`terminal` se guarda como 0/1).
  Map<String, Object?> toMap() => {
        'order_number': orderNumber,
        'status': status,
        'current_step': currentStep,
        'correlation_id': correlationId,
        'failure_reason': failureReason,
        'terminal': terminal ? 1 : 0,
        'updated_at': dateTimeToText(updatedAt),
      };

  Map<String, dynamic> toJson() => {
        'orderNumber': orderNumber,
        'status': status,
        'currentStep': currentStep,
        'correlationId': correlationId,
        'failureReason': failureReason,
        'terminal': terminal,
        'updatedAt': dateTimeToText(updatedAt),
      };
}
