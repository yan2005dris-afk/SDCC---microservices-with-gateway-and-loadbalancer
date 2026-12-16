import 'package:material_ui/material_ui.dart';

/// Intención visual de un estado.
enum StatusTone { neutral, info, success, warning, danger }

/// Etiqueta compacta de estado con color por intención.
class StatusChip extends StatelessWidget {
  const StatusChip({
    required this.label,
    this.tone = StatusTone.neutral,
    super.key,
  });

  final String label;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch (tone) {
      StatusTone.neutral => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      StatusTone.info => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
      ),
      StatusTone.success => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      StatusTone.warning => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      StatusTone.danger => (colors.errorContainer, colors.onErrorContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Estado del pedido que devuelve `order-service` (`PENDING`, `CONFIRMED`…).
class OrderStatusChip extends StatelessWidget {
  const OrderStatusChip({required this.status, super.key});

  final String status;

  /// Texto en español del estado, o el valor crudo si es desconocido.
  static String labelFor(String status) => switch (status.toUpperCase()) {
    'PENDING' => 'Pendiente',
    'CONFIRMED' => 'Confirmado',
    'COMPLETED' => 'Completado',
    'CANCELLED' || 'CANCELED' => 'Cancelado',
    '' => 'Sin estado',
    _ => status,
  };

  static StatusTone toneFor(String status) => switch (status.toUpperCase()) {
    'COMPLETED' => StatusTone.success,
    'CONFIRMED' => StatusTone.info,
    'PENDING' => StatusTone.warning,
    'CANCELLED' || 'CANCELED' => StatusTone.danger,
    _ => StatusTone.neutral,
  };

  @override
  Widget build(BuildContext context) =>
      StatusChip(label: labelFor(status), tone: toneFor(status));
}

/// Estado de la Saga (`SagaStatus` de `order-service`).
class SagaStatusChip extends StatelessWidget {
  const SagaStatusChip({required this.status, super.key});

  final String status;

  /// Texto en español del estado de la Saga.
  static String labelFor(String status) => switch (status.toUpperCase()) {
    'STARTED' => 'Iniciada',
    'INVENTORY_RESERVED' => 'Inventario reservado',
    'PAYMENT_PENDING' => 'Pago pendiente',
    'PAYMENT_AUTHORIZED' => 'Pago autorizado',
    'FULFILLMENT_PENDING' => 'Preparando pedido',
    'COMPLETED' => 'Completada',
    'COMPENSATING' => 'Compensando',
    'COMPENSATED' => 'Compensada',
    'FAILED' => 'Fallida',
    '' => 'Sin estado',
    _ => status,
  };

  static StatusTone toneFor(String status) => switch (status.toUpperCase()) {
    'COMPLETED' => StatusTone.success,
    'FAILED' || 'COMPENSATED' => StatusTone.danger,
    'COMPENSATING' => StatusTone.warning,
    'PAYMENT_PENDING' => StatusTone.warning,
    'STARTED' ||
    'INVENTORY_RESERVED' ||
    'PAYMENT_AUTHORIZED' ||
    'FULFILLMENT_PENDING' => StatusTone.info,
    _ => StatusTone.neutral,
  };

  @override
  Widget build(BuildContext context) =>
      StatusChip(label: labelFor(status), tone: toneFor(status));
}
