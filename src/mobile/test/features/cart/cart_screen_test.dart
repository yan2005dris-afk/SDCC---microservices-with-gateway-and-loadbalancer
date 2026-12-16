import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';
import 'package:sdcc_mobile/features/cart/domain/cart.dart';
import 'package:sdcc_mobile/features/cart/presentation/amount_format.dart';
import 'package:sdcc_mobile/features/cart/presentation/cart_screen.dart';

import 'support/cart_fakes.dart';

void main() {
  late FakeCartStorage storage;

  Widget buildCart({Cart saved = const Cart(), GoRouter? router}) {
    storage = FakeCartStorage(saved);
    final overrides = [cartStorageProvider.overrideWithValue(storage)];
    if (router != null) {
      return ProviderScope(
        overrides: overrides,
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      );
    }
    return ProviderScope(
      overrides: overrides,
      child: MaterialApp(theme: AppTheme.light, home: const CartScreen()),
    );
  }

  testWidgets('lista las líneas con su cantidad y el total', (tester) async {
    await tester.pumpWidget(buildCart(saved: sampleCart()));
    await tester.pumpAndSettle();

    expect(find.text('Laptop Pro 16'), findsOneWidget);
    expect(find.text('Teclado mecánico'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text(formatAmount(3849.97)), findsWidgets);
    expect(find.byKey(const Key('cart_total')), findsOneWidget);
  });

  testWidgets('incrementar suma una unidad y actualiza el total', (
    tester,
  ) async {
    await tester.pumpWidget(buildCart(saved: sampleCart()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cart_increment_PROD-001')));
    await tester.pumpAndSettle();

    expect(find.text('3'), findsOneWidget);
    expect(storage.cart.itemByCode('PROD-001')?.quantity, 3);
    expect(find.text(formatAmount(storage.cart.total)), findsWidgets);
  });

  testWidgets('decrementar baja la cantidad y se desactiva en una unidad', (
    tester,
  ) async {
    await tester.pumpWidget(buildCart(saved: sampleCart()));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cart_decrement_PROD-001')));
    await tester.pumpAndSettle();
    expect(storage.cart.itemByCode('PROD-001')?.quantity, 1);

    final decrement = tester.widget<IconButton>(
      find.byKey(const Key('cart_decrement_PROD-001')),
    );
    expect(decrement.onPressed, isNull);
  });

  testWidgets('quitar la última línea deja el carrito vacío', (tester) async {
    await tester.pumpWidget(buildCart(saved: const Cart().addItem(laptop)));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cart_remove_PROD-001')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cart_empty_state')), findsOneWidget);
    expect(find.byKey(const Key('cart_checkout_button')), findsNothing);
    expect(storage.cart.isEmpty, isTrue);
  });

  testWidgets('carrito vacío muestra estado vacío sin botón de checkout', (
    tester,
  ) async {
    await tester.pumpWidget(buildCart());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('cart_empty_state')), findsOneWidget);
    expect(find.text('Tu carrito está vacío'), findsOneWidget);
    expect(find.byKey(const Key('cart_checkout_button')), findsNothing);
  });

  testWidgets('el botón de checkout navega a /checkout', (tester) async {
    final router = GoRouter(
      initialLocation: '/cart',
      routes: [
        GoRoute(path: '/cart', builder: (_, __) => const CartScreen()),
        GoRoute(
          path: '/checkout',
          builder: (_, __) => const Scaffold(body: Text('checkout destino')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(buildCart(saved: sampleCart(), router: router));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('cart_checkout_button')));
    await tester.pumpAndSettle();

    expect(find.text('checkout destino'), findsOneWidget);
  });
}
