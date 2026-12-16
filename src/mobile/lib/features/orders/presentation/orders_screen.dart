import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/order.dart';

import '../application/orders_dependencies.dart';
import '../application/orders_providers.dart';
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
    final lastUpdated = ref.watch(ordersLastUpdatedProvider).value;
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
              data: (items) => items.isEmpty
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
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final order = items[index];
                        final orderNumber = order.orderNumber;
                        return _OrderTile(
                          order: order,
                          onTap: orderNumber == null
                              ? null
                              : () => _openOrder(context, order),
                        );
                      },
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
