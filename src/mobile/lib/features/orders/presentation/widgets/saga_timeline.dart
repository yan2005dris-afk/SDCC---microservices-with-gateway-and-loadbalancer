import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';

/// Línea de tiempo vertical de los hitos de una Saga.
///
/// Los hitos los deriva `SagaTimeline` del estado actual: completados, el
/// actual, pendientes y el fallo (si lo hay).
class SagaTimelineView extends StatelessWidget {
  const SagaTimelineView({required this.entries, super.key});

  final List<SagaTimelineEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Text(
        'Todavía no hay hitos para mostrar.',
        style: Theme.of(context).textTheme.bodyMedium,
      );
    }
    return Column(
      children: [
        for (var index = 0; index < entries.length; index++)
          _TimelineRow(
            entry: entries[index],
            isLast: index == entries.length - 1,
          ),
      ],
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({required this.entry, required this.isLast});

  final SagaTimelineEntry entry;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, color) = switch (entry.phase) {
      SagaTimelinePhase.completed => (Icons.check_circle, colors.primary),
      SagaTimelinePhase.current => (Icons.radio_button_checked, colors.primary),
      SagaTimelinePhase.pending => (
        Icons.radio_button_unchecked,
        colors.outline,
      ),
      SagaTimelinePhase.failed => (Icons.error, colors.error),
    };
    final isHighlighted =
        entry.phase == SagaTimelinePhase.current ||
        entry.phase == SagaTimelinePhase.failed;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Icon(icon, size: 20, color: color),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: colors.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
              child: Text(
                entry.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isHighlighted ? FontWeight.w600 : null,
                  color: entry.phase == SagaTimelinePhase.pending
                      ? colors.onSurfaceVariant
                      : entry.phase == SagaTimelinePhase.failed
                      ? colors.error
                      : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
