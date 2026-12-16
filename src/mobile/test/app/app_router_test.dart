import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_router.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/cart/presentation/cart_screen.dart';
import 'package:sdcc_mobile/features/cart/presentation/checkout_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/product_detail_screen.dart';
import 'package:sdcc_mobile/features/orders/presentation/order_detail_screen.dart';
import 'package:sdcc_mobile/features/orders/presentation/orders_screen.dart';
import 'package:sdcc_mobile/features/profile/presentation/profile_screen.dart';

import '../features/auth/support/auth_fakes.dart';

void main() {
  group('app router', () {
    late GoRouter router;
    late ValueNotifier<int> refresh;
    late SessionGate gate;

    setUp(() {
      gate = SessionGate.signedIn;
      refresh = ValueNotifier<int>(0);
      router = createAppRouter(
        sessionGate: () => gate,
        refreshListenable: refresh,
      );
    });

    tearDown(() {
      router.dispose();
      refresh.dispose();
    });

    Widget buildTestApp() {
      // El login es un ConsumerWidget: necesita un ProviderScope. El estado de
      // sesión del router es inyectado, así que basta con un controlador fijo.
      return ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => FakeAuthController(null)),
        ],
        child: MaterialApp.router(routerConfig: router, theme: AppTheme.light),
      );
    }

    testWidgets('con sesión, la raíz lleva al catálogo', (tester) async {
      await tester.pumpWidget(buildTestApp());
      router.go('/');
      await tester.pumpAndSettle();

      expect(find.byType(CatalogScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('sin sesión, cualquier ruta lleva al login', (tester) async {
      gate = SessionGate.signedOut;
      await tester.pumpWidget(buildTestApp());

      router.go('/orders');
      await tester.pumpAndSettle();

      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('mientras restaura la sesión no redirige', (tester) async {
      gate = SessionGate.restoring;
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      expect(find.byType(CatalogScreen), findsOneWidget);
    });

    testWidgets('al cambiar la sesión reevalúa la ruta actual', (tester) async {
      await tester.pumpWidget(buildTestApp());
      await tester.pumpAndSettle();

      gate = SessionGate.signedOut;
      refresh.value++;
      await tester.pumpAndSettle();

      expect(find.text('Iniciar sesión'), findsOneWidget);

      // Tras el login, el guard saca al usuario del login.
      gate = SessionGate.signedIn;
      refresh.value++;
      await tester.pumpAndSettle();

      expect(find.byType(CatalogScreen), findsOneWidget);
    });

    testWidgets('declara todas las rutas del scaffold con sesión', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());

      final routes = <String, Type>{
        '/catalog': CatalogScreen,
        '/orders': OrdersScreen,
        '/profile': ProfileScreen,
        '/catalog/sku-123': ProductDetailScreen,
        '/cart': CartScreen,
        '/checkout': CheckoutScreen,
        '/orders/order-42': OrderDetailScreen,
      };

      for (final route in routes.entries) {
        router.go(route.key);
        // Pumps finitos: varias pantallas muestran un spinner mientras sus
        // dependencias nativas no resuelven en el entorno de test.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byType(route.value), findsOneWidget, reason: route.key);
      }
    });

    testWidgets('con sesión, /login redirige al catálogo', (tester) async {
      await tester.pumpWidget(buildTestApp());

      router.go('/login');
      await tester.pumpAndSettle();

      expect(find.byType(CatalogScreen), findsOneWidget);
    });

    testWidgets('mantiene el stack del detalle al cambiar de tab', (
      tester,
    ) async {
      await tester.pumpWidget(buildTestApp());
      router.go('/catalog/sku-123');
      await tester.pumpAndSettle();

      expect(find.byType(ProductDetailScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.text('Pedidos'));
      await tester.pumpAndSettle();
      expect(find.byType(OrdersScreen), findsOneWidget);

      await tester.tap(find.text('Catálogo'));
      await tester.pumpAndSettle();
      expect(find.byType(ProductDetailScreen), findsOneWidget);
    });

    testWidgets('usa Material 3 y maneja rutas desconocidas', (tester) async {
      await tester.pumpWidget(buildTestApp());
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));

      expect(app.theme!.useMaterial3, isTrue);

      router.go('/unknown');
      await tester.pumpAndSettle();
      expect(find.text('Page not found'), findsOneWidget);
    });
  });
}
