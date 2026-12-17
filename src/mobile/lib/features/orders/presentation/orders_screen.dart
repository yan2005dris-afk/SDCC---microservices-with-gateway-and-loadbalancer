import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';

import '../application/orders_dependencies.dart';
import '../application/orders_providers.dart';
import '../application/pending_order_actions.dart';
import 'order_error_message.dart';
import 'order_formats.dart';
import 'widgets/message_state.dart';
import 'widgets/offline_banner.dart';
import 'widgets/status_chip.dart';
import 'widgets/sync_status_label.dart';

/// Historial de pedidos: caché local primero y remoto en segundo plano.
///
/// Muestra el origen de los datos (banner si no hay conexión), la fecha de la
/// última sincronización y estados de carga, vacío y error con reintento.
class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key, this.onOrderSelected});

  /// Navegación inyectable en tests; por defecto abre el detalle del pedido.
  final void Function(Order order)? onOrderSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection =
        ref.watch(connectionStatusProvider).value ?? ConnectionStatus.online;
    final orders = ref.watch(ordersHistoryProvider);
    final pending = ref.watch(pendingOrdersProvider).value ?? const [];
    final lastUpdated = ref.watch(ordersLastUpdatedProvider).value;
    // Si la cola se reduce, la sincronización envió pedidos: se refresca el
    // historial para que aparezcan ya confirmados por el servidor.
    ref.listen(pendingOrdersProvider, (previous, next) {
      final before = previous?.value?.length ?? 0;
      final after = next.value?.length ?? 0;
      if (after < before) unawaited(_refreshQuietly(ref));
    });
    final theme = Theme.of(context);

    return Column(
      children: [
        OfflineBanner(status: connection),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Mis pedidos', style: theme.textTheme.titleLarge),
                    const SizedBox(height: 4),
                    SyncStatusLabel(
                      key: const Key('orders_last_updated'),
                      lastUpdatedAt: lastUpdated,
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('orders_refresh_button'),
                tooltip: 'Actualizar pedidos',
                onPressed: () => _refresh(context, ref),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refresh(context, ref),
            child: orders.when(
              loading: () => const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(key: Key('orders_loading')),
                ),
              ),
              error: (error, _) => ListView(
                children: [
                  MessageState(
                    key: const Key('orders_error_state'),
                    icon: Icons.error_outline,
                    title: 'No se pudieron cargar los pedidos',
                    message: orderErrorMessage(error),
                    actionLabel: 'Reintentar',
                    onAction: () => ref.invalidate(ordersHistoryProvider),
                  ),
                ],
              ),
              data: (items) => items.isEmpty && pending.isEmpty
                  ? ListView(
                      children: const [
                        MessageState(
                          key: Key('orders_empty_state'),
                          icon: Icons.receipt_long_outlined,
                          title: 'Todavía no hay pedidos',
                          message:
                              'Cuando hagas un pedido aparecerá aquí, también '
                              'sin conexión.',
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        for (final operation in pending) ...[
                          _PendingOrderTile(
                            operation: operation,
                            onRestore: () =>
                                _restoreToCart(context, ref, operation),
                            onDiscard: () => _discard(context, ref, operation),
                          ),
                          const SizedBox(height: 8),
                        ],
                        for (final order in items) ...[
                          _OrderTile(
                            order: order,
                            onTap: order.orderNumber == null
                                ? null
                                : () => _openOrder(context, order),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  void _openOrder(BuildContext context, Order order) {
    final orderNumber = order.orderNumber;
    if (orderNumber == null) return;
    final onSelected = onOrderSelected;
    if (onSelected != null) {
      onSelected(order);
      return;
    }
    context.go('/orders/${Uri.encodeComponent(orderNumber)}');
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    // Se captura antes del await para no usar el context tras una pausa.
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dependencies = await ref.read(ordersDependenciesProvider.future);
      await dependencies.orders.refresh();
      // El usuario pidió actualizar: también se reconfirma la conexión para
      // que el aviso no quede desfasado respecto a los datos.
      unawaited(dependencies.connectivity.checkNow());
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            orderErrorMessage(
              error,
              fallback:
                  'No se pudieron actualizar los pedidos. Inténtalo de nuevo.',
            ),
          ),
        ),
      );
    }
  }

  Future<void> _restoreToCart(
    BuildContext context,
    WidgetRef ref,
    PendingOperation operation,
  ) => _runAction(
    context,
    () => ref.read(pendingOrderActionsProvider).restoreToCart(operation),
    done: 'Producto devuelto al carrito.',
  );

  Future<void> _discard(
    BuildContext context,
    WidgetRef ref,
    PendingOperation operation,
  ) => _runAction(
    context,
    () => ref.read(pendingOrderActionsProvider).discard(operation),
    done: 'Pedido rechazado descartado.',
  );

  static Future<void> _runAction(
    BuildContext context,
    Future<void> Function() action, {
    required String done,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(done)));
    } on Exception {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No se pudo completar la acción. Inténtalo de nuevo.'),
        ),
      );
    }
  }

  /// Refresco disparado por la sincronización: sin avisos al usuario.
  static Future<void> _refreshQuietly(WidgetRef ref) async {
    try {
      final dependencies = await ref.read(ordersDependenciesProvider.future);
      await dependencies.orders.refresh();
    } on Exception {
      // El historial conserva la caché; el próximo refresco lo reintentará.
    }
  }
}

/// Pedido hecho sin conexión que sigue en la cola local.
///
/// Si el servidor lo rechazó de forma definitiva se muestra en rojo con el
/// motivo y las acciones «Restaurar al carrito» y «Descartar».
class _PendingOrderTile extends StatelessWidget {
  const _PendingOrderTile({
    required this.operation,
    required this.onRestore,
    required this.onDiscard,
  });

  final PendingOperation operation;
  final VoidCallback onRestore;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rejected = operation.isFailed;
    final background = rejected
        ? colors.errorContainer
        : colors.tertiaryContainer;
    final foreground = rejected
        ? colors.onErrorContainer
        : colors.onTertiaryContainer;
    final payload = operation.payloadJson;
    final productCode = payload?['productCode'] as String? ?? '—';
    final quantity = payload?['quantity'] as int? ?? 0;
    final lastError = operation.lastError;
    final nextRetryAt = operation.nextRetryAt;
    final key = operation.idempotencyKey;
    return Card(
      key: Key('pending_order_$key'),
      margin: EdgeInsets.zero,
      color: background,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  rejected ? Icons.error_outline : Icons.schedule,
                  size: 18,
                  color: foreground,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    rejected
                        ? 'Rechazado por el servidor'
                        : 'Pendiente de sincronizar',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: foreground,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text('$productCode × $quantity'),
            const SizedBox(height: 2),
            Text(
              rejected
                  ? 'Registrado ${formatDateTime(operation.createdAt)} · no '
                        'se enviará de nuevo'
                  : 'Registrado ${formatDateTime(operation.createdAt)} · se '
                        'enviará al volver la conexión',
              style: theme.textTheme.bodySmall,
            ),
            if (lastError != null) ...[
              const SizedBox(height: 4),
              Text(
                rejected ? 'Motivo: $lastError' : 'Último intento: $lastError',
                key: Key('pending_order_error_$key'),
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (!rejected && nextRetryAt != null) ...[
              const SizedBox(height: 2),
              Text(
                'Próximo reintento: ${formatDateTime(nextRetryAt)}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (rejected) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  FilledButton.tonalIcon(
                    key: Key('pending_order_restore_$key'),
                    onPressed: onRestore,
                    icon: const Icon(Icons.add_shopping_cart),
                    label: const Text('Restaurar al carrito'),
                  ),
                  TextButton(
                    key: Key('pending_order_discard_$key'),
                    onPressed: onDiscard,
                    child: const Text('Descartar'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order, this.onTap});

  final Order order;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final orderNumber = order.orderNumber ?? 'Pedido #${order.id}';
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        key: Key('order_tile_${order.orderNumber ?? order.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      orderNumber,
                      style: theme.textTheme.titleMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OrderStatusChip(status: order.status),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    formatItemCount(order.items.length),
                    style: theme.textTheme.bodySmall,
                  ),
                  const Spacer(),
                  Text(
                    formatAmount(order.totalAmount),
                    style: theme.textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.history,
                    size: 14,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    formatDateTime(order.createdAt),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
