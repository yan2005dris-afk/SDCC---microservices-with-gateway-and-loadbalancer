import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sdcc_mobile/app/app_shell.dart';
import 'package:sdcc_mobile/app/route_error_screen.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/presentation/login_screen.dart';
import 'package:sdcc_mobile/features/cart/presentation/cart_screen.dart';
import 'package:sdcc_mobile/features/cart/presentation/checkout_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/product_detail_screen.dart';
import 'package:sdcc_mobile/features/orders/presentation/order_detail_screen.dart';
import 'package:sdcc_mobile/features/orders/presentation/orders_screen.dart';
import 'package:sdcc_mobile/features/profile/presentation/profile_screen.dart';

/// Estado de sesión que necesita el router para decidir la redirección.
enum SessionGate {
  /// Restaurando el token al arrancar: no se redirige para no parpadear.
  restoring,
  signedOut,
  signedIn,
}

/// Consulta el estado de sesión en el momento de cada redirección.
typedef SessionGateReader = SessionGate Function();

/// Rutas de la app con guard de sesión.
///
/// - Sin sesión, cualquier ruta lleva a `/login`.
/// - Con sesión, `/login` lleva al catálogo (por ejemplo, tras el login).
/// - Mientras se restaura la sesión no se redirige.
///
/// [sessionGate] es inyectable para probar sin Riverpod y [refreshListenable]
/// debe avisar cada vez que cambie la sesión (go_router reevalúa el redirect).
GoRouter createAppRouter({
  SessionGateReader? sessionGate,
  Listenable? refreshListenable,
}) {
  // Por defecto se asume sesión iniciada: mantiene el router navegable cuando
  // se usa sin guard (tests antiguos o pantallas sueltas).
  final readGate = sessionGate ?? () => SessionGate.signedIn;

  return GoRouter(
    initialLocation: '/catalog',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final gate = readGate();
      if (gate == SessionGate.restoring) return null;

      final atLogin = state.matchedLocation == '/login';
      if (gate == SessionGate.signedOut) {
        return atLogin ? null : '/login';
      }
      return atLogin ? '/catalog' : null;
    },
    routes: [
      GoRoute(path: '/', redirect: (context, state) => '/catalog'),
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/catalog',
                builder: (context, state) => const CatalogScreen(),
                routes: [
                  GoRoute(
                    path: ':productCode',
                    builder: (context, state) => ProductDetailScreen(
                      productCode: state.pathParameters['productCode'] ?? '',
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/orders',
                builder: (context, state) => const OrdersScreen(),
                routes: [
                  GoRoute(
                    path: ':orderNumber',
                    builder: (context, state) => OrderDetailScreen(
                      orderNumber: state.pathParameters['orderNumber'] ?? '',
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(path: '/cart', builder: (context, state) => const CartScreen()),
      GoRoute(
        path: '/checkout',
        builder: (context, state) => const CheckoutScreen(),
      ),
    ],
    errorBuilder: (context, state) => const RouteErrorScreen(),
  );
}

/// Router de la app conectado a la sesión de Riverpod.
///
/// Se refresca solo cuando cambia [authControllerProvider]: al restaurar, al
/// hacer login (redirige a `/catalog`) y al cerrar sesión (vuelve a `/login`).
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(authControllerProvider, (_, __) => refresh.value++);

  final router = createAppRouter(
    sessionGate: () {
      final auth = ref.read(authControllerProvider);
      if (auth.isLoading && !auth.hasValue) return SessionGate.restoring;
      return auth.value == null ? SessionGate.signedOut : SessionGate.signedIn;
    },
    refreshListenable: refresh,
  );

  ref.onDispose(() {
    refresh.dispose();
    router.dispose();
  });
  return router;
});
