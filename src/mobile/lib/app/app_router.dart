import 'package:go_router/go_router.dart';
import 'package:sdcc_mobile/app/app_shell.dart';
import 'package:sdcc_mobile/app/route_error_screen.dart';
import 'package:sdcc_mobile/features/auth/presentation/login_screen.dart';
import 'package:sdcc_mobile/features/cart/presentation/cart_screen.dart';
import 'package:sdcc_mobile/features/cart/presentation/checkout_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_screen.dart';
import 'package:sdcc_mobile/features/catalog/presentation/product_detail_screen.dart';
import 'package:sdcc_mobile/features/orders/presentation/order_detail_screen.dart';
import 'package:sdcc_mobile/features/orders/presentation/orders_screen.dart';
import 'package:sdcc_mobile/features/profile/presentation/profile_screen.dart';

GoRouter createAppRouter() {
  return GoRouter(
    initialLocation: '/catalog',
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
