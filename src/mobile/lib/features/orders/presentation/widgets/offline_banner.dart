import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';

/// Aviso de que la pantalla trabaja con datos guardados.
///
/// No ocupa espacio cuando hay conexión completa con el backend.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({required this.status, super.key});

  final ConnectionStatus status;

  @override
  Widget build(BuildContext context) {
    final (message, icon) = switch (status) {
      ConnectionStatus.online => (null, Icons.cloud_done_outlined),
      ConnectionStatus.offlineDevice => (
        'Sin conexión: se muestran los datos guardados.',
        Icons.wifi_off,
      ),
      ConnectionStatus.backendUnavailable => (
        'Servidor no disponible: se muestran los datos guardados.',
        Icons.cloud_off,
      ),
    };
    if (message == null) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    return Container(
      key: const Key('offline_banner'),
      width: double.infinity,
      color: colors.tertiaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colors.onTertiaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onTertiaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}
