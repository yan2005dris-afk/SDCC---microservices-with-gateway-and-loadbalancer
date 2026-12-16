import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/features/catalog/application/catalog_providers.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_format.dart';

/// Detalle de un producto del catálogo local.
///
/// No hace peticiones propias: reutiliza [productsStateProvider], que ya
/// emite la caché y refresca en segundo plano. Desde aquí se puede agregar el
/// producto al carrito con [onAddToCartProvider].
class ProductDetailScreen extends ConsumerStatefulWidget {
  const ProductDetailScreen({required this.productCode, super.key});

  final String productCode;

  @override
  ConsumerState<ProductDetailScreen> createState() =>
      _ProductDetailScreenState();
}

class _ProductDetailScreenState extends ConsumerState<ProductDetailScreen> {
  bool _adding = false;

  void _retry() {
    ref.invalidate(productRepositoryProvider);
    ref.invalidate(productsStateProvider);
  }

  Future<void> _addToCart(Product product) async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      await ref.read(onAddToCartProvider)(product, 1);
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Producto agregado al carrito.')),
      );
    } on Object {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('No se pudo agregar al carrito.')),
      );
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(productsStateProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
          child: Row(
            children: [
              const BackButton(),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Detalle del producto',
                  style: Theme.of(context).textTheme.titleLarge,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: _buildBody(state)),
      ],
    );
  }

  Widget _buildBody(AsyncValue<ProductsState> state) {
    if (state.hasValue) {
      final product = _findProduct(state.requireValue.items);
      return product == null
          ? _ProductNotFound(productCode: widget.productCode)
          : _ProductContent(
              product: product,
              adding: _adding,
              onAddToCart: () => _addToCart(product),
            );
    }
    if (state.hasError) {
      return _DetailError(
        message: _errorMessage(state.error!),
        onRetry: _retry,
      );
    }
    return const Center(
      key: Key('product_detail_loading'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Cargando producto…'),
        ],
      ),
    );
  }

  Product? _findProduct(List<Product> items) {
    for (final item in items) {
      if (item.productCode == widget.productCode) return item;
    }
    return null;
  }

  static String _errorMessage(Object error) {
    if (error is AppException) return error.message;
    return 'No se pudo cargar el producto. Revisa tu conexión e inténtalo de '
        'nuevo.';
  }
}

/// Contenido del producto: nombre, descripción, precio, stock y carrito.
class _ProductContent extends StatelessWidget {
  const _ProductContent({
    required this.product,
    required this.adding,
    required this.onAddToCart,
  });

  final Product product;
  final bool adding;
  final VoidCallback onAddToCart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = product.stock > 0;
    final description = product.description;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          product.name,
          key: const Key('product_detail_name'),
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(
          'Código: ${product.productCode}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (description != null && description.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(description, style: theme.textTheme.bodyLarge),
        ],
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Precio', style: theme.textTheme.labelMedium),
                      const SizedBox(height: 4),
                      Text(
                        formatPrice(product.unitPrice),
                        key: const Key('product_detail_price'),
                        style: theme.textTheme.headlineMedium,
                      ),
                    ],
                  ),
                ),
                _StockBadge(stock: product.stock),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          key: const Key('product_add_to_cart_button'),
          onPressed: available && !adding ? onAddToCart : null,
          icon: adding
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.add_shopping_cart),
          label: const Text('Agregar al carrito'),
        ),
        if (!available) ...[
          const SizedBox(height: 8),
          Text(
            'Producto agotado por el momento.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ],
    );
  }
}

/// Stock disponible como etiqueta; en rojo cuando no hay unidades.
class _StockBadge extends StatelessWidget {
  const _StockBadge({required this.stock});

  final int stock;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final available = stock > 0;
    return Container(
      key: const Key('product_detail_stock'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: available ? colors.secondaryContainer : colors.errorContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        available ? 'Stock: $stock' : 'Agotado',
        style: TextStyle(
          color: available
              ? colors.onSecondaryContainer
              : colors.onErrorContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// El código no existe en el catálogo local.
class _ProductNotFound extends StatelessWidget {
  const _ProductNotFound({required this.productCode});

  final String productCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('product_detail_not_found'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('Producto no encontrado', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'No hay ningún producto «$productCode» en el catálogo local.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).maybePop(),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Volver al catálogo'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Error sin producto que mostrar, con reintento.
class _DetailError extends StatelessWidget {
  const _DetailError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('product_detail_error'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: theme.colorScheme.error,
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
