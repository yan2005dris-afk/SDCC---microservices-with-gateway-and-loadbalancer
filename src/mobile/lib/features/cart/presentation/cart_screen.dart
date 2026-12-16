import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';

import '../application/cart_controller.dart';
import '../domain/cart.dart';
import 'amount_format.dart';

/// Carrito: líneas con cantidad editable, total y paso al checkout.
class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartState = ref.watch(cartControllerProvider);
    final cart = cartState.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Cart')),
      body: SafeArea(
        child: switch ((cart, cartState.hasError)) {
          (null, true) => _CartError(
            message: _errorMessage(cartState.error),
            onRetry: () => ref.invalidate(cartControllerProvider),
          ),
          (null, false) => const Center(child: CircularProgressIndicator()),
          (final Cart value, _) when value.isEmpty => const _EmptyCart(),
          (final Cart value, _) => _CartList(cart: value),
        },
      ),
    );
  }

  static String _errorMessage(Object? error) {
    if (error is AppException) return error.message;
    return 'No se pudo abrir el carrito. Inténtalo de nuevo.';
  }
}

class _CartList extends ConsumerWidget {
  const _CartList({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(cartControllerProvider.notifier);
    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            key: const Key('cart_screen_list'),
            padding: const EdgeInsets.all(16),
            itemCount: cart.items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = cart.items[index];
              return _CartItemCard(
                item: item,
                onIncrement: () => controller.increment(item.productCode),
                onDecrement: item.quantity > 1
                    ? () => controller.decrement(item.productCode)
                    : null,
                onRemove: () => controller.remove(item.productCode),
              );
            },
          ),
        ),
        _TotalBar(cart: cart),
      ],
    );
  }
}

class _CartItemCard extends StatelessWidget {
  const _CartItemCard({
    required this.item,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });

  final CartItem item;
  final VoidCallback onIncrement;
  final VoidCallback? onDecrement;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: Key('cart_item_${item.productCode}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.name, style: theme.textTheme.titleMedium),
                      Text(item.productCode, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('cart_remove_${item.productCode}'),
                  tooltip: 'Quitar del carrito',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: onRemove,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                IconButton.outlined(
                  key: Key('cart_decrement_${item.productCode}'),
                  tooltip: 'Una unidad menos',
                  icon: const Icon(Icons.remove),
                  onPressed: onDecrement,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    '${item.quantity}',
                    key: Key('cart_quantity_${item.productCode}'),
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton.outlined(
                  key: Key('cart_increment_${item.productCode}'),
                  tooltip: 'Una unidad más',
                  icon: const Icon(Icons.add),
                  onPressed: onIncrement,
                ),
                const Spacer(),
                Text(
                  formatAmount(item.subtotal),
                  key: Key('cart_subtotal_${item.productCode}'),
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

class _TotalBar extends StatelessWidget {
  const _TotalBar({required this.cart});

  final Cart cart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text('Total', style: theme.textTheme.titleMedium),
                const Spacer(),
                Text(
                  formatAmount(cart.total),
                  key: const Key('cart_total'),
                  style: theme.textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('cart_checkout_button'),
                onPressed: () => context.push('/checkout'),
                icon: const Icon(Icons.shopping_cart_checkout),
                label: const Text('Ir a checkout'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.shopping_cart_outlined,
              size: 56,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Tu carrito está vacío',
              key: const Key('cart_empty_state'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'Agrega productos del catálogo para comprarlos.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('cart_go_catalog_button'),
              onPressed: () => context.go('/catalog'),
              child: const Text('Ver catálogo'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartError extends StatelessWidget {
  const _CartError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: colors.error),
            const SizedBox(height: 12),
            Text(
              message,
              key: const Key('cart_error_message'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }
}
