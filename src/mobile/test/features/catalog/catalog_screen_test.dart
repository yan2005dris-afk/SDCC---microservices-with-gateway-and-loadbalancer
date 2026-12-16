import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/features/catalog/application/catalog_providers.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_screen.dart';

import 'support/catalog_fakes.dart';

void main() {
  final cachedAt = DateTime(2026, 1, 2, 3, 4);

  testWidgets('con caché muestra productos, fecha y banner offline', (
    tester,
  ) async {
    final repository = FakeProductRepository(
      initial: ProductsState(
        items: const [laptop],
        source: DataSource.cache,
        lastUpdatedAt: cachedAt,
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.text('Laptop Pro 16'), findsOneWidget);
    expect(find.text('Última actualización: 02/01/2026 03:04'), findsOneWidget);
    expect(find.byKey(const Key('catalog_offline_banner')), findsOneWidget);
    expect(find.byKey(const Key('catalog_loading')), findsNothing);
  });

  testWidgets('con datos remotos y conexión no muestra el banner', (
    tester,
  ) async {
    final repository = FakeProductRepository(
      initial: ProductsState(
        items: const [laptop],
        source: DataSource.remote,
        lastUpdatedAt: cachedAt,
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('catalog_offline_banner')), findsNothing);
  });

  testWidgets('sin conexión avisa aunque el origen sea remoto', (tester) async {
    final repository = FakeProductRepository(
      initial: ProductsState(items: const [laptop], source: DataSource.remote),
    );
    final connectivity = FakeConnectivityService(
      ConnectionStatus.offlineDevice,
    );
    addTearDown(repository.dispose);
    addTearDown(connectivity.dispose);

    await tester.pumpWidget(
      buildCatalogApp(repository: repository, connectivity: connectivity),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('catalog_offline_banner')), findsOneWidget);
    expect(find.textContaining('Sin conexión'), findsOneWidget);

    // Al recuperar la red el banner desaparece sin recargar la pantalla.
    connectivity.emit(ConnectionStatus.online);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('catalog_offline_banner')), findsNothing);
  });

  testWidgets('la búsqueda filtra por nombre y por código', (tester) async {
    final repository = FakeProductRepository(
      initial: const ProductsState(
        items: [laptop, keyboard],
        source: DataSource.remote,
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('catalog_search_field')),
      'teclado',
    );
    await tester.pump();
    expect(find.text('Teclado mecánico'), findsOneWidget);
    expect(find.text('Laptop Pro 16'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('catalog_search_field')),
      'PROD-001',
    );
    await tester.pump();
    expect(find.text('Laptop Pro 16'), findsOneWidget);
    expect(find.text('Teclado mecánico'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('catalog_search_field')),
      'zzz',
    );
    await tester.pump();
    expect(find.byKey(const Key('catalog_no_results')), findsOneWidget);

    await tester.tap(find.byKey(const Key('catalog_clear_search')));
    await tester.pump();
    expect(find.text('Laptop Pro 16'), findsOneWidget);
    expect(find.text('Teclado mecánico'), findsOneWidget);
  });

  testWidgets('catálogo vacío muestra estado vacío, no pantalla en blanco', (
    tester,
  ) async {
    final repository = FakeProductRepository(
      initial: const ProductsState(source: DataSource.remote),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('catalog_empty')), findsOneWidget);
    expect(find.text('El catálogo está vacío'), findsOneWidget);
  });

  testWidgets('mientras carga muestra indicador con texto', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productsStateProvider.overrideWithValue(const AsyncValue.loading()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CatalogScreen()),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('catalog_loading')), findsOneWidget);
    expect(find.text('Cargando catálogo…'), findsOneWidget);
  });

  testWidgets('un error de carga muestra mensaje y reintento', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productsStateProvider.overrideWithValue(
            AsyncValue<ProductsState>.error(
              const NetworkException(),
              StackTrace.empty,
            ),
          ),
          productRepositoryProvider.overrideWithValue(
            AsyncValue<ProductRepository>.error(
              const NetworkException(),
              StackTrace.empty,
            ),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CatalogScreen()),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('catalog_error')), findsOneWidget);
    expect(
      find.text('No hay conexión. Revisa tu red e inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('catalog_retry_button')), findsOneWidget);
  });

  testWidgets('reintentar tras un error vuelve a suscribirse y recupera', (
    tester,
  ) async {
    final repository = FakeProductRepository(
      initial: const ProductsState(items: [laptop], source: DataSource.remote),
    )..watchError = const NetworkException();
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('catalog_error')), findsOneWidget);

    repository.watchError = null;
    await tester.tap(find.byKey(const Key('catalog_retry_button')));
    await tester.pumpAndSettle();

    expect(repository.watchCalls, greaterThan(1));
    expect(find.text('Laptop Pro 16'), findsOneWidget);
  });

  testWidgets('deslizar hacia abajo refresca el catálogo', (tester) async {
    final repository = FakeProductRepository(
      initial: ProductsState(
        items: const [laptop],
        source: DataSource.cache,
        lastUpdatedAt: cachedAt,
      ),
      refreshedState: const ProductsState(
        items: [laptop, keyboard],
        source: DataSource.remote,
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();

    await tester.fling(
      find.byType(CustomScrollView),
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();

    expect(repository.refreshCalls, 1);
    expect(find.text('Teclado mecánico'), findsOneWidget);
    expect(find.byKey(const Key('catalog_offline_banner')), findsNothing);
  });

  testWidgets('los cambios del repositorio se reflejan en la lista', (
    tester,
  ) async {
    final repository = FakeProductRepository(
      initial: ProductsState(
        items: const [laptop],
        source: DataSource.cache,
        lastUpdatedAt: cachedAt,
      ),
    );
    addTearDown(repository.dispose);

    await tester.pumpWidget(buildCatalogApp(repository: repository));
    await tester.pumpAndSettle();
    expect(find.text('Teclado mecánico'), findsNothing);

    repository.emit(
      ProductsState(
        items: const [laptop, keyboard],
        source: DataSource.remote,
        lastUpdatedAt: cachedAt.add(const Duration(minutes: 1)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Teclado mecánico'), findsOneWidget);
    expect(find.byKey(const Key('catalog_offline_banner')), findsNothing);
  });

  testWidgets('al tocar un producto navega a su detalle', (tester) async {
    final repository = FakeProductRepository(
      initial: const ProductsState(items: [laptop], source: DataSource.remote),
    );
    addTearDown(repository.dispose);
    final router = GoRouter(
      initialLocation: '/catalog',
      routes: [
        GoRoute(
          path: '/catalog',
          builder: (context, state) => const Scaffold(body: CatalogScreen()),
          routes: [
            GoRoute(
              path: ':productCode',
              builder: (context, state) => Scaffold(
                body: Text('detalle ${state.pathParameters['productCode']}'),
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productRepositoryProvider.overrideWithValue(
            AsyncValue.data(repository),
          ),
          catalogConnectivityServiceProvider.overrideWithValue(
            FakeConnectivityService(),
          ),
        ],
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('catalog_product_PROD-001')));
    await tester.pumpAndSettle();

    expect(find.text('detalle PROD-001'), findsOneWidget);
  });
}
