import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/order_item.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';

import '../application/orders_dependencies.dart';
import '../application/orders_providers.dart';
import 'order_error_message.dart';
import 'order_formats.dart';
import 'widgets/message_state.dart';
import 'widgets/offline_banner.dart';
import 'widgets/saga_timeline.dart';
import 'widgets/status_chip.dart';
import 'widgets/sync_status_label.dart';

/// Detalle de un pedido y línea de tiempo de su Saga.
///
/// Todo se lee de la caché local (con refresco remoto en segundo plano), así
/// que la pantalla funciona sin conexión y muestra la fecha de los datos.
class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({required this.orderNumber, super.key});

  final String orderNumber;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (orderNumber.isEmpty) {
      return const MessageState(
        icon: Icons.receipt_long_outlined,
        title: 'Pedido no encontrado',
        message: 'La ruta no incluye un número de pedido.',
      );
    }
    final connection =
        ref.watch(connectionStatusProvider).value ?? ConnectionStatus.online;
    final order = ref.watch(orderByNumberProvider(orderNumber));
    final saga = ref.watch(sagaProvider(orderNumber));

    return Column(
      children: [
        OfflineBanner(status: connection),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refresh(context, ref),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _Header(
                  orderNumber: orderNumber,
                  onBack: () => _goBack(context),
                  onRefresh: () => _refresh(context, ref),
                ),
                const SizedBox(height: 8),
                _OrderSection(state: order),
                const SizedBox(height: 12),
                _SagaSection(
                  state: saga,
                  onRetry: () => ref.invalidate(sagaProvider(orderNumber)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/orders');
    }
  }

  Future<void> _refresh(BuildContext context, WidgetRef ref) async {
    // Se captura antes del await para no usar el context tras una pausa.
    final messenger = ScaffoldMessenger.of(context);
    try {
      final dependencies = await ref.read(ordersDependenciesProvider.future);
      await Future.wait([
        dependencies.orders.refresh(),
        dependencies.sagas.refresh(orderNumber),
      ]);
    } on Exception catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(orderErrorMessage(error))));
    }
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.orderNumber,
    required this.onBack,
    required this.onRefresh,
  });

  final String orderNumber;
  final VoidCallback onBack;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          key: const Key('order_detail_back_button'),
          tooltip: 'Volver a pedidos',
          onPressed: onBack,
          icon: const Icon(Icons.arrow_back),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pedido', style: theme.textTheme.bodySmall),
              Text(
                orderNumber,
                style: theme.textTheme.titleLarge,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        IconButton(
          key: const Key('order_detail_refresh_button'),
          tooltip: 'Actualizar pedido y Saga',
          onPressed: onRefresh,
          icon: const Icon(Icons.refresh),
        ),
      ],
    );
  }
}

class _OrderSection extends StatelessWidget {
  const _OrderSection({required this.state});

  final AsyncValue<Order?> state;

  @override
  Widget build(BuildContext context) {
    return state.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: CircularProgressIndicator(key: Key('order_detail_loading')),
          ),
        ),
      ),
      error: (error, _) => Card(
        child: MessageState(
          key: const Key('order_detail_error_state'),
          icon: Icons.error_outline,
          title: 'No se pudo cargar el pedido',
          message: orderErrorMessage(error),
        ),
      ),
      data: (order) => order == null
          ? const Card(
              child: MessageState(
                key: Key('order_detail_missing_state'),
                icon: Icons.receipt_long_outlined,
                title: 'Pedido no guardado',
                message:
                    'Todavía no hay datos locales de este pedido. Se mostrarán '
                    'cuando el servidor responda.',
              ),
            )
          : _OrderCard(order: order),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final items = order.items;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.orderNumber ?? 'Pedido #${order.id}',
                    style: theme.textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                OrderStatusChip(status: order.status),
              ],
            ),
            if (order.customerName.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                order.customerName,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                _Meta(
                  icon: Icons.history,
                  text: formatDateTime(order.createdAt),
                ),
                _Meta(
                  icon: Icons.payments_outlined,
                  text: formatAmount(order.totalAmount),
                ),
              ],
            ),
            const Divider(height: 24),
            if (items.isEmpty)
              Text(
                'Sin líneas guardadas para este pedido.',
                style: theme.textTheme.bodyMedium,
              )
            else
              for (final item in items) _ItemRow(item: item),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});

  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.productName, style: theme.textTheme.bodyMedium),
                Text(
                  '${item.quantity} × ${formatAmount(item.unitPrice)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(formatAmount(item.subtotal), style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}

class _SagaSection extends StatelessWidget {
  const _SagaSection({required this.state, required this.onRetry});

  final AsyncValue<SagaState> state;
  final VoidCallback onRetry;

  /// Estados en los que la Saga terminó mal aunque falte `failureReason`.
  static const _failureStatuses = {'FAILED', 'COMPENSATED', 'COMPENSATING'};

  @override
  Widget build(BuildContext context) {
    final saga = state.value?.saga;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Estado de la Saga',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (saga != null) SagaStatusChip(status: saga.status),
              ],
            ),
            const SizedBox(height: 8),
            ...state.when(
              loading: () => const [
                LinearProgressIndicator(key: Key('saga_loading')),
              ],
              error: (error, _) => [
                MessageState(
                  key: const Key('saga_error_state'),
                  icon: Icons.error_outline,
                  title: 'No se pudo cargar la Saga',
                  message: orderErrorMessage(error),
                  actionLabel: 'Reintentar',
                  onAction: onRetry,
                ),
              ],
              data: (value) => _body(context, value),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _body(BuildContext context, SagaState value) {
    final theme = Theme.of(context);
    final saga = value.saga;
    if (saga == null) {
      return [
        MessageState(
          key: const Key('saga_empty_state'),
          icon: Icons.timeline,
          title: 'Sin estado de la Saga',
          message:
              'No hay estado guardado para este pedido. Se actualizará al '
              'refrescar.',
          actionLabel: 'Reintentar',
          onAction: onRetry,
        ),
      ];
    }

    final failure = saga.failureReason?.trim();
    final failed =
        (failure != null && failure.isNotEmpty) ||
        _failureStatuses.contains(saga.status.toUpperCase());
    return [
      Row(
        children: [
          Icon(
            value.source == DataSource.remote
                ? Icons.cloud_done_outlined
                : Icons.cloud_off,
            size: 16,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            value.source == DataSource.remote
                ? 'Actualizado desde el servidor'
                : 'Mostrando datos guardados',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
      const SizedBox(height: 4),
      SyncStatusLabel(
        key: const Key('saga_last_updated'),
        lastUpdatedAt: value.lastUpdatedAt,
        prefix: 'Saga actualizada',
      ),
      if (saga.currentStep != null) ...[
        const SizedBox(height: 8),
        _Meta(icon: Icons.stairs_outlined, text: 'Paso: ${saga.currentStep}'),
      ],
      if (saga.correlationId != null) ...[
        const SizedBox(height: 4),
        _Meta(
          icon: Icons.fingerprint,
          text: 'Correlación: ${saga.correlationId}',
        ),
      ],
      if (saga.terminal) ...[
        const SizedBox(height: 8),
        const StatusChip(label: 'Estado terminal'),
      ],
      if (failed) ...[
        const SizedBox(height: 12),
        Container(
          key: const Key('saga_failure_state'),
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.error_outline,
                size: 18,
                color: theme.colorScheme.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  (failure != null && failure.isNotEmpty)
                      ? failure
                      : 'La Saga terminó con error.',
                  style: TextStyle(color: theme.colorScheme.onErrorContainer),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 16),
      Text('Línea de tiempo', style: theme.textTheme.titleSmall),
      const SizedBox(height: 8),
      SagaTimelineView(entries: value.timeline),
    ];
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}
