import 'package:sdcc_mobile/data/models/saga.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';

/// Fase de un hito de la línea de tiempo de una Saga.
enum SagaTimelinePhase { completed, current, pending, failed }

/// Hito de la línea de tiempo de una Saga.
class SagaTimelineEntry {
  const SagaTimelineEntry({
    required this.status,
    required this.label,
    required this.phase,
  });

  /// Estado del backend que representa el hito.
  final String status;

  /// Texto listo para mostrar.
  final String label;

  final SagaTimelinePhase phase;
}

/// Deriva una línea de tiempo a partir del estado actual de la Saga.
///
/// El backend solo expone el estado persistido (no el historial), así que la
/// línea se infiere del estado: hitos del camino feliz ya completados, el
/// actual y los pendientes. En estados de compensación no se puede saber qué
/// hitos se alcanzaron antes, así que se muestran pendientes y se añade el
/// estado final.
abstract final class SagaTimeline {
  static const _milestones = [
    (status: 'STARTED', label: 'Pedido creado'),
    (status: 'INVENTORY_RESERVED', label: 'Inventario reservado'),
    (status: 'PAYMENT_AUTHORIZED', label: 'Pago autorizado'),
    (status: 'FULFILLMENT_PENDING', label: 'Preparación del pedido'),
    (status: 'COMPLETED', label: 'Pedido completado'),
  ];

  /// Hitos completados según el estado reportado por el backend.
  static const _completedByStatus = {
    'STARTED': 1,
    'INVENTORY_RESERVED': 2,
    'PAYMENT_PENDING': 2,
    'PAYMENT_AUTHORIZED': 3,
    'FULFILLMENT_PENDING': 3,
    'COMPLETED': 5,
  };

  static const _compensating = 'COMPENSATING';
  static const _failureStatuses = {_compensating, 'COMPENSATED', 'FAILED'};

  /// Hitos de [saga], o lista vacía si no hay estado local.
  static List<SagaTimelineEntry> from(Saga? saga) {
    if (saga == null) return const [];
    final status = saga.status;
    if (_failureStatuses.contains(status)) {
      return [
        for (final milestone in _milestones)
          SagaTimelineEntry(
            status: milestone.status,
            label: milestone.label,
            phase: SagaTimelinePhase.pending,
          ),
        SagaTimelineEntry(
          status: status,
          label: status == _compensating
              ? 'Compensando la Saga'
              : 'Saga finalizada con error',
          phase: status == _compensating
              ? SagaTimelinePhase.current
              : SagaTimelinePhase.failed,
        ),
      ];
    }
    final completed = _completedByStatus[status] ?? 0;
    return [
      for (var i = 0; i < _milestones.length; i++)
        SagaTimelineEntry(
          status: _milestones[i].status,
          label: _milestones[i].label,
          phase: i < completed
              ? SagaTimelinePhase.completed
              : i == completed
              ? SagaTimelinePhase.current
              : SagaTimelinePhase.pending,
        ),
    ];
  }
}

/// Estado de la Saga de un pedido emitido por [SagaRepository.watchSaga].
class SagaState {
  const SagaState({
    this.saga,
    this.source = DataSource.cache,
    this.lastUpdatedAt,
    this.timeline = const [],
  });

  /// Último estado persistido, o `null` si aún no hay caché.
  final Saga? saga;

  final DataSource source;

  /// Fecha de actualización del estado (la del backend si la trae).
  final DateTime? lastUpdatedAt;

  /// Hitos derivados del estado actual.
  final List<SagaTimelineEntry> timeline;
}

/// Consulta del estado y la línea de tiempo de la Saga de un pedido.
abstract class SagaRepository {
  /// Emite primero la caché y luego la refresca en segundo plano.
  Stream<SagaState> watchSaga(String orderNumber);

  /// Fuerza un intento de refresco remoto para [orderNumber].
  Future<void> refresh(String orderNumber);
}
