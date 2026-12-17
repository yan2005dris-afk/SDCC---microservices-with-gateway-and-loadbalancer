import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/models/order.dart';

import '../application/cart_controller.dart';
import '../application/checkout_controller.dart';
import '../domain/cart.dart';
import '../domain/checkout_outcome.dart';
import 'amount_format.dart';

/// Checkout: envía el carrito y muestra sin ambigüedad el resultado.
///
/// - Confirmado: el backend respondió; el carrito ya se vació.
/// - Pendiente: no hubo respuesta; el pedido quedó registrado en la cola
///   local, el carrito se vació y **no** se afirma que exista en el servidor.
///   Su estado en vivo se sigue en Pedidos.
/// - Rechazado: el servidor dio un mensaje definitivo; el carrito se conserva.
class CheckoutScreen extends ConsumerWidget {
  const CheckoutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartControllerProvider).value ?? const Cart();
    final checkout = ref.watch(checkoutControllerProvider);
    final outcome = checkout.value;

    final Widget result;
    if (checkout.isLoading) {
      result = const _SendingCard();
    } else if (checkout.hasError) {
      result = _UnexpectedErrorCard(
        message: _errorMessage(checkout.error),
        onRetry: () => _retry(ref),
      );
    } else if (outcome is CheckoutConfirmed) {
      result = _ConfirmedCard(outcome: outcome);
    } else if (outcome is CheckoutPending) {
      result = _PendingCard(
        outcome: outcome,
        onViewOrders: () => context.go('/orders'),
      );
    } else if (outcome is CheckoutRejected) {
      result = _RejectedCard(
        outcome: outcome,
        onRetry: () => _retry(ref),
        onBackToCart: () => context.go('/cart'),
      );
    } else if (cart.isEmpty) {
      result = const _EmptyCheckout();
    } else {
      result = _ConfirmCard(
        onSubmit: () => ref.read(checkoutControllerProvider.notifier).submit(),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!cart.isEmpty) ...[
              _CartSummary(cart: cart),
              const SizedBox(height: 16),
            ],
            result,
          ],
        ),
      ),
    );
  }

  static void _retry(WidgetRef ref) {
    final controller = ref.read(checkoutControllerProvider.notifier);
    controller.reset();
    controller.submit();
  }

  static String _errorMessage(Object? error) {
    if (error is AppException) return error.message;
    return 'No se pudo completar el envío. Revisa tu conexión e inténtalo de nuevo.';
  }
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tu compra', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final item in cart.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    Expanded(child: Text('${item.name} × ${item.quantity}')),
                    Text(formatAmount(item.subtotal)),
                  ],
                ),
              ),
            const Divider(height: 20),
            Row(
              children: [
                Text('Total', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text(
                  formatAmount(cart.total),
                  key: const Key('checkout_total'),
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmCard extends StatelessWidget {
  const _ConfirmCard({required this.onSubmit});

  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Se creará un pedido por cada producto del carrito. '
          'Si no hay conexión, la operación quedará pendiente de sincronizar.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('checkout_confirm_button'),
          onPressed: onSubmit,
          icon: const Icon(Icons.check_circle_outline),
          label: const Text('Confirmar pedido'),
        ),
      ],
    );
  }
}

class _SendingCard extends StatelessWidget {
  const _SendingCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const CircularProgressIndicator(key: Key('checkout_loading')),
            const SizedBox(height: 16),
            Text(
              'Enviando pedido…',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'Esperando la confirmación del servidor. No cierres la app.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmedCard extends StatelessWidget {
  const _ConfirmedCard({required this.outcome});

  final CheckoutConfirmed outcome;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _ResultCard(
      key: const Key('checkout_result_confirmed'),
      background: colors.primaryContainer,
      foreground: colors.onPrimaryContainer,
      icon: Icons.check_circle,
      title: 'Pedido confirmado',
      children: [
        const Text('El servidor confirmó tu compra.'),
        for (final order in outcome.confirmedOrders) _OrderLine(order: order),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              onPressed: () => context.go('/orders'),
              child: const Text('Ver mis pedidos'),
            ),
            OutlinedButton(
              onPressed: () => context.go('/catalog'),
              child: const Text('Seguir comprando'),
            ),
          ],
        ),
      ],
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.outcome, required this.onViewOrders});

  final CheckoutPending outcome;
  final VoidCallback onViewOrders;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _ResultCard(
      key: const Key('checkout_result_pending'),
      background: theme.colorScheme.tertiaryContainer,
      foreground: theme.colorScheme.onTertiaryContainer,
      icon: Icons.schedule,
      title: 'Pedido registrado · pendiente de sincronizar',
      children: [
        const Text(
          'Tu pedido quedó guardado en el teléfono y se enviará '
          'automáticamente cuando vuelva la conexión. Aún no hay '
          'confirmación del servidor.',
        ),
        const SizedBox(height: 8),
        const Text('Puedes seguir su estado en Pedidos.'),
        for (final (index, operation) in outcome.pendingOperations.indexed)
          if (operation.lastError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Detalle: ${operation.lastError}',
                key: Key('checkout_pending_error_$index'),
                style: theme.textTheme.bodySmall,
              ),
            ),
        if (outcome.confirmedOrders.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final order in outcome.confirmedOrders) _OrderLine(order: order),
        ],
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('checkout_pending_view_orders'),
          onPressed: onViewOrders,
          child: const Text('Ver mis pedidos'),
        ),
      ],
    );
  }
}

class _RejectedCard extends StatelessWidget {
  const _RejectedCard({
    required this.outcome,
    required this.onRetry,
    required this.onBackToCart,
  });

  final CheckoutRejected outcome;
  final VoidCallback onRetry;
  final VoidCallback onBackToCart;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _ResultCard(
      key: const Key('checkout_result_rejected'),
      background: colors.errorContainer,
      foreground: colors.onErrorContainer,
      icon: Icons.error_outline,
      title: 'Pedido rechazado',
      children: [
        Text(outcome.message, key: const Key('checkout_rejected_message')),
        const SizedBox(height: 8),
        const Text('El carrito se conserva para que corrijas los datos.'),
        if (outcome.confirmedOrders.isNotEmpty) ...[
          const SizedBox(height: 8),
          for (final order in outcome.confirmedOrders) _OrderLine(order: order),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton(
              key: const Key('checkout_retry_button'),
              onPressed: onRetry,
              child: const Text('Reintentar'),
            ),
            OutlinedButton(
              onPressed: onBackToCart,
              child: const Text('Volver al carrito'),
            ),
          ],
        ),
      ],
    );
  }
}

class _UnexpectedErrorCard extends StatelessWidget {
  const _UnexpectedErrorCard({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return _ResultCard(
      key: const Key('checkout_result_error'),
      background: colors.errorContainer,
      foreground: colors.onErrorContainer,
      icon: Icons.cloud_off,
      title: 'No se pudo enviar el pedido',
      children: [
        Text(message, key: const Key('checkout_error_message')),
        const SizedBox(height: 8),
        const Text('El carrito se conserva: puedes revisarlo y reintentar.'),
        const SizedBox(height: 12),
        FilledButton(
          key: const Key('checkout_retry_button'),
          onPressed: onRetry,
          child: const Text('Reintentar'),
        ),
      ],
    );
  }
}

class _EmptyCheckout extends StatelessWidget {
  const _EmptyCheckout();

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const Key('checkout_empty_state'),
      children: [
        const Icon(Icons.remove_shopping_cart_outlined, size: 48),
        const SizedBox(height: 12),
        const Text('No hay artículos para confirmar.'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => context.go('/catalog'),
          child: const Text('Ir al catálogo'),
        ),
      ],
    );
  }
}

class _OrderLine extends StatelessWidget {
  const _OrderLine({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final reference = order.orderNumber ?? '#${order.id}';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        'Pedido $reference · ${formatAmount(order.totalAmount)}',
        key: Key('checkout_order_${order.id}'),
      ),
    );
  }
}

/// Tarjeta base de resultado con color, icono y título inequívocos.
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.background,
    required this.foreground,
    required this.icon,
    required this.title,
    required this.children,
    super.key,
  });

  final Color background;
  final Color foreground;
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: foreground),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          DefaultTextStyle.merge(
            style: TextStyle(color: foreground),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}
