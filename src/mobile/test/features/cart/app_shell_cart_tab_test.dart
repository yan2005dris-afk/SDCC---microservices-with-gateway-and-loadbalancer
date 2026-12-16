import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_shell.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';
import 'package:sdcc_mobile/features/cart/domain/cart.dart';

import 'support/cart_fakes.dart';

void main() {
  GoRouter buildRouter() => GoRouter(
    initialLocation: '/catalog',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/catalog',
                builder: (_, __) => const Text('catálogo fake'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (_, __) => const Text('pedidos fake'),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, __) => const Text('perfil fake'),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/cart', builder: (_, __) => const Text('carrito fake')),
    ],
  );

  Widget buildShell({Cart saved = const Cart()}) {
    final router = buildRouter();
    addTearDown(router.dispose);
    return ProviderScope(
      overrides: [
        cartStorageProvider.overrideWithValue(FakeCartStorage(saved)),
      ],
      child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
    );
  }

  testWidgets('la tab del carrito muestra el badge y abre /cart', (
    tester,
  ) async {
    await tester.pumpWidget(buildShell(saved: sampleCart()));
    await tester.pumpAndSettle();

    expect(find.text('3'), findsOneWidget);

    await tester.tap(find.text('Carrito'));
    await tester.pumpAndSettle();

    expect(find.text('carrito fake'), findsOneWidget);
  });

  testWidgets('las tabs de rama mantienen su índice seleccionado', (
    tester,
  ) async {
    await tester.pumpWidget(buildShell());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pedidos'));
    await tester.pumpAndSettle();
    expect(find.text('pedidos fake'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );

    await tester.tap(find.text('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('perfil fake'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      3,
    );
  });
}
