import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/features/cart/presentation/cart_tab_badge.dart';

/// Shell con las tabs de la app.
///
/// Además de las tres ramas (Catálogo, Pedidos, Perfil) la barra incluye el
/// acceso al carrito con su badge de unidades; no es una rama del shell: abre
/// la ruta `/cart` encima de la tab actual.
class AppShell extends ConsumerWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  /// Rama del shell que corresponde a cada tab (el carrito no es rama).
  static const _branchByDestination = <int, int>{0: 0, 2: 1, 3: 2};

  /// Tab que debe verse seleccionada para cada rama.
  static const _destinationByBranch = <int, int>{0: 0, 1: 2, 2: 3};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('SDCC Mobile')),
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _destinationByBranch[navigationShell.currentIndex] ?? 0,
        onDestinationSelected: (index) {
          final branch = _branchByDestination[index];
          if (branch == null) {
            // Tab del carrito: es una acción, no una rama.
            context.push('/cart');
            return;
          }
          navigationShell.goBranch(
            branch,
            initialLocation: branch == navigationShell.currentIndex,
          );
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.store_outlined),
            selectedIcon: Icon(Icons.store),
            label: 'Catálogo',
          ),
          NavigationDestination(
            icon: CartTabBadge(icon: Icons.shopping_cart_outlined),
            selectedIcon: CartTabBadge(icon: Icons.shopping_cart),
            label: 'Carrito',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Pedidos',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Perfil',
          ),
        ],
      ),
    );
  }
}
