import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/sync/sync_providers.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';

import '../application/profile_providers.dart';
import 'profile_format.dart';

/// Pantalla de perfil (issues #60 y #61).
///
/// Reúne los datos del usuario de la sesión, el estado de conectividad, la
/// última sincronización por recurso, las operaciones pendientes, el flush
/// manual de la cola («Sincronizar ahora») y el cierre de sesión.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _loggingOut = false;

  @override
  void initState() {
    super.initState();
    // El servicio solo publica cambios: al abrir la pantalla se pide el estado.
    unawaited(ref.read(connectivityServiceProvider).checkNow());
  }

  Future<void> _logout() async {
    setState(() => _loggingOut = true);
    try {
      // El router escucha la sesión: al quedar vacía vuelve a /login.
      await ref.read(authControllerProvider.notifier).logout();
    } on Exception {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo cerrar la sesión. Inténtalo de nuevo.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    if (auth.isLoading && !auth.hasValue) {
      return const Center(
        child: CircularProgressIndicator(key: Key('profile_loading')),
      );
    }

    final user = auth.value;
    if (user == null) {
      return _SignedOutView(error: auth.error);
    }

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _UserCard(user: user),
          const SizedBox(height: 12),
          const _ConnectivityCard(),
          const SizedBox(height: 12),
          const _SyncStatusCard(),
          const SizedBox(height: 12),
          _SessionCard(loggingOut: _loggingOut, onLogout: _logout),
        ],
      ),
    );
  }
}

/// Usuario de la sesión con sus iniciales.
class _UserCard extends StatelessWidget {
  const _UserCard({required this.user});

  final AuthUser user;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _ProfileSection(
      title: 'Cuenta',
      child: Row(
        children: [
          CircleAvatar(radius: 28, child: Text(_initials(user.name))),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  key: const Key('profile_user_name'),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  user.email,
                  key: const Key('profile_user_email'),
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Hasta dos iniciales; `?` si el nombre viene vacío.
  static String _initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word.substring(0, 1).toUpperCase())
        .join();
    return words.isEmpty ? '?' : words;
  }
}

/// Estado de red + backend, actualizado con el stream del servicio.
class _ConnectivityCard extends ConsumerWidget {
  const _ConnectivityCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncStatus = ref.watch(connectionStatusProvider);
    // Antes del primer evento del stream se muestra el estado actual.
    final status =
        asyncStatus.value ?? ref.watch(connectivityServiceProvider).current;
    final colors = Theme.of(context).colorScheme;

    final (
      IconData icon,
      String label,
      String detail,
      Color color,
    ) = switch (status) {
      ConnectionStatus.online => (
        Icons.cloud_done_outlined,
        'En línea',
        'El servidor responde.',
        colors.primary,
      ),
      ConnectionStatus.offlineDevice => (
        Icons.cloud_off_outlined,
        'Sin conexión',
        'El dispositivo no tiene red.',
        colors.error,
      ),
      ConnectionStatus.backendUnavailable => (
        Icons.cloud_queue_outlined,
        'Servidor no disponible',
        'Hay red, pero el backend no responde.',
        colors.error,
      ),
    };

    return _ProfileSection(
      title: 'Conectividad',
      child: Row(
        key: const Key('profile_connection_status'),
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  key: const Key('profile_connection_label'),
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(detail, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Última sincronización por recurso, cola de operaciones pendientes y flush
/// manual de la cola.
class _SyncStatusCard extends ConsumerWidget {
  const _SyncStatusCard();

  static const _knownResources = [
    SyncResource.products,
    SyncResource.orders,
    SyncResource.sagas,
  ];

  static const _resourceLabels = {
    SyncResource.products: 'Catálogo',
    SyncResource.orders: 'Pedidos',
    SyncResource.sagas: 'Sagas',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lastSync = ref.watch(lastSyncByResourceProvider);
    final pending = ref.watch(pendingOperationsCountProvider);
    final sync = ref.watch(syncStatusProvider);
    final syncing = sync.value?.syncing ?? false;
    final entries = lastSync.value ?? const <String, DateTime>{};
    final extraResources =
        entries.keys
            .where((resource) => !_knownResources.contains(resource))
            .toList()
          ..sort();
    final resources = [..._knownResources, ...extraResources];
    final pendingCount = pending.value;

    return _ProfileSection(
      title: 'Sincronización',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final resource in resources)
            _SyncResourceRow(
              resource: resource,
              label: _resourceLabels[resource] ?? resource,
              lastSync: entries[resource],
            ),
          const Divider(height: 24),
          Row(
            children: [
              const Icon(Icons.outbox_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  pendingCount == null
                      ? 'Consultando pendientes…'
                      : pendingOperationsLabel(pendingCount),
                  key: const Key('profile_pending_operations'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Flush manual de la cola: el automático lo dispara SyncService al
          // reconectar; este botón lo fuerza cuando el usuario lo pide.
          OutlinedButton.icon(
            key: const Key('profile_sync_now_button'),
            onPressed: sync.hasValue && !syncing
                ? () => _syncNow(context, ref)
                : null,
            icon: syncing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(syncing ? 'Sincronizando…' : 'Sincronizar ahora'),
          ),
          if (sync.value?.lastError != null) ...[
            const SizedBox(height: 8),
            Text(
              sync.value!.lastError!,
              key: const Key('profile_sync_last_error'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }

  /// Vacía la cola ahora; los errores se muestran sin cerrar la pantalla.
  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sync = await ref.read(syncServiceProvider.future);
      await sync.syncNow();
    } on Exception catch (error) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            error is AppException
                ? error.message
                : 'No se pudo sincronizar. Inténtalo de nuevo.',
          ),
        ),
      );
    }
  }
}

class _SyncResourceRow extends StatelessWidget {
  const _SyncResourceRow({
    required this.resource,
    required this.label,
    required this.lastSync,
  });

  final String resource;
  final String label;
  final DateTime? lastSync;

  @override
  Widget build(BuildContext context) {
    return Padding(
      key: Key('profile_sync_$resource'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(
            formatSyncTimestamp(lastSync),
            key: Key('profile_sync_value_$resource'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Acciones de sesión: el cierre de sesión limpia el dispositivo y sale.
class _SessionCard extends StatelessWidget {
  const _SessionCard({required this.loggingOut, required this.onLogout});

  final bool loggingOut;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return _ProfileSection(
      title: 'Sesión',
      child: FilledButton.tonalIcon(
        key: const Key('profile_logout_button'),
        onPressed: loggingOut ? null : onLogout,
        icon: const Icon(Icons.logout),
        label: Text(loggingOut ? 'Cerrando sesión…' : 'Cerrar sesión'),
      ),
    );
  }
}

/// Tarjeta con título común a todas las secciones del perfil.
class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

/// Sin sesión (el router normalmente ya habrá llevado a /login).
class _SignedOutView extends StatelessWidget {
  const _SignedOutView({this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final failure = error;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.person_off_outlined, size: 40),
            const SizedBox(height: 12),
            Text(
              'No hay una sesión activa.',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (failure != null) ...[
              const SizedBox(height: 8),
              Text(
                failure is AppException
                    ? failure.message
                    : 'No se pudo cargar la sesión.',
                key: const Key('profile_auth_error'),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
