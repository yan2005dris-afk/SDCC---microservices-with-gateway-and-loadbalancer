import 'package:material_ui/material_ui.dart';

import '../order_formats.dart';

/// Fecha de última actualización de un recurso (historial o Saga).
class SyncStatusLabel extends StatelessWidget {
  const SyncStatusLabel({
    required this.lastUpdatedAt,
    this.prefix = 'Última actualización',
    super.key,
  });

  final DateTime? lastUpdatedAt;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final text = lastUpdatedAt == null
        ? '$prefix: sin sincronizar'
        : '$prefix: ${formatDateTime(lastUpdatedAt)}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.schedule,
          size: 14,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
