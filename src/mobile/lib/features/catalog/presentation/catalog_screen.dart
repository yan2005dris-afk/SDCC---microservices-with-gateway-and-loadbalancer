import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/features/catalog/application/catalog_providers.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_format.dart';

/// Catálogo de productos con búsqueda local y lectura offline-first.
///
/// Muestra siempre uno de estos estados: carga, error, vacío o listado. Con
/// datos en caché el listado sigue visible aunque el Gateway no responda, con
/// banner offline y la fecha de la última sincronización.
class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _refreshing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Fuerza un refresco remoto; el estado del stream refleja el resultado.
  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      final repository = await ref.read(productRepositoryProvider.future);
      await repository.refresh();
    } on Object {
      // Sin conexión el repositorio conserva la caché; el banner ya lo indica.
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  /// Reintenta la construcción del repositorio y la suscripción al catálogo.
  void _retry() {
    ref.invalidate(productRepositoryProvider);
    ref.invalidate(productsStateProvider);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  /// Filtro local por nombre, código o descripción (sin distinguir mayúsculas).
  List<Product> _filter(List<Product> items) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return items;
    return [
      for (final product in items)
        if (product.name.toLowerCase().contains(query) ||
            product.productCode.toLowerCase().contains(query) ||
            (product.description?.toLowerCase().contains(query) ?? false))
          product,
    ];
  }

  void _openProduct(Product product) {
    context.go('/catalog/${Uri.encodeComponent(product.productCode)}');
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(productsStateProvider);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            key: const Key('catalog_search_field'),
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Buscar productos…',
              isDense: true,
              border: const OutlineInputBorder(),
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      key: const Key('catalog_clear_search'),
                      tooltip: 'Limpiar búsqueda',
                      icon: const Icon(Icons.clear),
                      onPressed: _clearSearch,
                    ),
            ),
          ),
        ),
        Expanded(child: _buildBody(state)),
      ],
    );
  }

  Widget _buildBody(AsyncValue<ProductsState> state) {
    if (state.hasValue) return _buildCatalog(state.requireValue);
    if (state.hasError) {
      return _CatalogError(
        message: _errorMessage(state.error!),
        onRetry: _retry,
      );
    }
    return const _CatalogLoading();
  }

  Widget _buildCatalog(ProductsState state) {
    final status = ref.watch(catalogConnectionStatusProvider).value;
    // `backendUnavailable` es el estado inicial del servicio (nadie ha probado
    // todavía), así que solo el modo avión se toma como falta de conexión
    // segura; el resto lo indica el origen de los datos.
    final offline =
        state.source == DataSource.cache ||
        status == ConnectionStatus.offlineDevice;
    final visible = _filter(state.items);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (offline) _OfflineBanner(status: status),
                  _LastUpdatedRow(
                    lastUpdatedAt: state.lastUpdatedAt,
                    refreshing: _refreshing,
                    onRefresh: _refresh,
                  ),
                ],
              ),
            ),
          ),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: _CatalogEmpty(
                query: _query.trim(),
                hasProducts: state.items.isNotEmpty,
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (context, index) {
                  final product = visible[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ProductCard(
                      product: product,
                      onTap: () => _openProduct(product),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  static String _errorMessage(Object error) {
    if (error is AppException) return error.message;
    return 'No se pudo cargar el catálogo. Revisa tu conexión e inténtalo de '
        'nuevo.';
  }
}

/// Indicador de carga con texto: la pantalla nunca queda en blanco.
class _CatalogLoading extends StatelessWidget {
  const _CatalogLoading();

  @override
  Widget build(BuildContext context) {
    return const Center(
      key: Key('catalog_loading'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Cargando catálogo…'),
        ],
      ),
    );
  }
}

/// Error sin datos que mostrar, con reintento.
class _CatalogError extends StatelessWidget {
  const _CatalogError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      key: const Key('catalog_error'),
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
              key: const Key('catalog_retry_button'),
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

/// Aviso de que el listado puede no estar al día.
class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({this.status});

  final ConnectionStatus? status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final message = status == ConnectionStatus.offlineDevice
        ? 'Sin conexión a internet. Mostrando los datos guardados.'
        : 'Mostrando datos guardados. Desliza para actualizar.';
    return Container(
      key: const Key('catalog_offline_banner'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.wifi_off, size: 20, color: colors.onTertiaryContainer),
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

/// Fecha de la última sincronización con el backend y refresco manual.
class _LastUpdatedRow extends StatelessWidget {
  const _LastUpdatedRow({
    required this.lastUpdatedAt,
    required this.refreshing,
    required this.onRefresh,
  });

  final DateTime? lastUpdatedAt;
  final bool refreshing;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(
          Icons.schedule,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            'Última actualización: ${formatTimestamp(lastUpdatedAt)}',
            key: const Key('catalog_last_updated'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        IconButton(
          key: const Key('catalog_refresh_button'),
          tooltip: 'Actualizar catálogo',
          visualDensity: VisualDensity.compact,
          onPressed: refreshing ? null : onRefresh,
          icon: refreshing
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.refresh),
        ),
      ],
    );
  }
}

/// Tarjeta de un producto del listado.
class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onTap});

  final Product product;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final outOfStock = product.stock <= 0;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        key: Key('catalog_product_${product.productCode}'),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.secondaryContainer,
          child: Icon(
            Icons.inventory_2_outlined,
            color: theme.colorScheme.onSecondaryContainer,
          ),
        ),
        title: Text(product.name),
        subtitle: Text(
          '${product.productCode} · '
          '${outOfStock ? 'Sin stock' : 'Stock: ${product.stock}'}',
        ),
        trailing: Text(
          formatPrice(product.unitPrice),
          style: theme.textTheme.titleMedium,
        ),
        onTap: onTap,
      ),
    );
  }
}

/// Catálogo sin productos o búsqueda sin coincidencias.
class _CatalogEmpty extends StatelessWidget {
  const _CatalogEmpty({required this.query, required this.hasProducts});

  final String query;

  /// Hay productos en caché pero el filtro no encontró ninguno.
  final bool hasProducts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final noResults = hasProducts || query.isNotEmpty;
    return Center(
      key: Key(noResults ? 'catalog_no_results' : 'catalog_empty'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              noResults ? Icons.search_off : Icons.inventory_2_outlined,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              noResults && query.isNotEmpty
                  ? 'Sin resultados para «$query»'
                  : noResults
                  ? 'No hay productos que coincidan'
                  : 'El catálogo está vacío',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              noResults
                  ? 'Prueba con otro nombre o código, o actualiza el catálogo.'
                  : 'Desliza hacia abajo o pulsa el botón de refresco para '
                        'intentar de nuevo.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
