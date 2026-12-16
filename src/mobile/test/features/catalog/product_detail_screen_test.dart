import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/features/catalog/application/catalog_providers.dart';
import 'package:sdcc_mobile/features/catalog/presentation/product_detail_screen.dart';

import 'support/catalog_fakes.dart';

void main() {
  const soldOut = Product(
    productCode: 'PROD-003',
    name: 'Monitor agotado',
    stock: 0,
    unitPrice: 299.5,
  );

  ProductsState catalogWith(List<Product> items) => ProductsState(
    items: items,
    source: DataSource.remote,
    lastUpdatedAt: DateTime(2026, 1, 2, 3, 4),
  );

  testWidgets('muestra nombre, precio, stock y botón de carrito', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildDetailApp(
        productCode: laptop.productCode,
        state: AsyncValue.data(catalogWith(const [laptop])),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product_detail_name')), findsOneWidget);
    expect(find.text('Laptop Pro 16'), findsOneWidget);
    expect(find.text('\$ 1899.99'), findsOneWidget);
    expect(find.text('Stock: 18'), findsOneWidget);
    expect(
      find.widgetWithText(FilledButton, 'Agregar al carrito'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('product_add_to_cart_button')),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('agregar al carrito llama al callback inyectado', (tester) async {
    final calls = <(Product, int)>[];
    await tester.pumpWidget(
      buildDetailApp(
        productCode: laptop.productCode,
        state: AsyncValue.data(catalogWith(const [laptop])),
        onAddToCart: (product, quantity) async {
          calls.add((product, quantity));
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('product_add_to_cart_button')));
    await tester.pumpAndSettle();

    expect(calls, hasLength(1));
    expect(calls.single.$1.productCode, laptop.productCode);
    expect(calls.single.$2, 1);
    expect(find.text('Producto agregado al carrito.'), findsOneWidget);
  });

  testWidgets('sin stock deshabilita el botón y avisa', (tester) async {
    await tester.pumpWidget(
      buildDetailApp(
        productCode: soldOut.productCode,
        state: AsyncValue.data(catalogWith(const [soldOut])),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Agotado'), findsOneWidget);
    expect(find.text('Producto agotado por el momento.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('product_add_to_cart_button')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('producto ausente del catálogo muestra no encontrado', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildDetailApp(
        productCode: 'PROD-404',
        state: AsyncValue.data(catalogWith(const [laptop])),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('product_detail_not_found')), findsOneWidget);
    expect(find.text('Producto no encontrado'), findsOneWidget);
    expect(find.textContaining('PROD-404'), findsOneWidget);
  });

  testWidgets('mientras carga muestra indicador con texto', (tester) async {
    await tester.pumpWidget(
      buildDetailApp(
        productCode: laptop.productCode,
        state: const AsyncValue.loading(),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('product_detail_loading')), findsOneWidget);
    expect(find.text('Cargando producto…'), findsOneWidget);
  });

  testWidgets('un error muestra mensaje y reintento', (tester) async {
    await tester.pumpWidget(
      buildDetailApp(
        productCode: laptop.productCode,
        state: AsyncValue.error(const NetworkException(), StackTrace.empty),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('product_detail_error')), findsOneWidget);
    expect(
      find.text('No hay conexión. Revisa tu red e inténtalo de nuevo.'),
      findsOneWidget,
    );
    expect(find.text('Reintentar'), findsOneWidget);
  });

  testWidgets('si agregar al carrito falla avisa y deja reintentar', (
    tester,
  ) async {
    await tester.pumpWidget(
      buildDetailApp(
        productCode: laptop.productCode,
        state: AsyncValue.data(catalogWith(const [laptop])),
        onAddToCart: (_, __) async => throw StateError('sin almacén'),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('product_add_to_cart_button')));
    await tester.pumpAndSettle();

    expect(find.text('No se pudo agregar al carrito.'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('product_add_to_cart_button')),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets('«Volver al catálogo» sale del detalle', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          productsStateProvider.overrideWithValue(
            AsyncValue.data(catalogWith(const [laptop])),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const ProductDetailScreen(productCode: 'PROD-404'),
                  ),
                ),
                child: const Text('abrir detalle'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('abrir detalle'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('product_detail_not_found')), findsOneWidget);

    await tester.tap(find.text('Volver al catálogo'));
    await tester.pumpAndSettle();

    expect(find.text('abrir detalle'), findsOneWidget);
    expect(find.byKey(const Key('product_detail_not_found')), findsNothing);
  });
}
