import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_router.dart';
import 'package:sdcc_mobile/app/app_theme.dart';

void main() {
  group('app router', () {
    late GoRouter router;

    setUp(() {
      router = createAppRouter();
    });

    tearDown(() {
      router.dispose();
    });

    Widget buildTestApp() {
      return MaterialApp.router(routerConfig: router, theme: AppTheme.light);
    }

    testWidgets('redirects the root route to the catalog tab', (tester) async {
      await tester.pumpWidget(buildTestApp());
      router.go('/');
      await tester.pumpAndSettle();

      expect(find.text('Catalog'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('declares all scaffold routes', (tester) async {
      await tester.pumpWidget(buildTestApp());

      const routes = <String, String>{
        '/login': 'Login',
        '/catalog': 'Catalog',
        '/orders': 'Orders',
        '/profile': 'Profile',
        '/catalog/sku-123': 'Product details',
        '/cart': 'Cart',
        '/checkout': 'Checkout',
        '/orders/order-42': 'Order details',
      };

      for (final route in routes.entries) {
        router.go(route.key);
        await tester.pumpAndSettle();
        expect(find.text(route.value), findsWidgets, reason: route.key);
      }
    });

    testWidgets('keeps the catalog detail stack when switching tabs', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      router.go('/catalog/sku-123');
      await tester.pumpAndSettle();

      expect(find.text('SKU: sku-123'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.text('Pedidos'));
      await tester.pumpAndSettle();
      expect(find.text('Orders'), findsOneWidget);

      await tester.tap(find.text('Catálogo'));
      await tester.pumpAndSettle();
      expect(find.text('SKU: sku-123'), findsOneWidget);
    });

    testWidgets('uses Material 3 and handles unknown locations', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

      expect(app.theme!.useMaterial3, isTrue);

      router.go('/unknown');
      await tester.pumpAndSettle();
      expect(find.text('Page not found'), findsOneWidget);
    });
  });
}
