import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/cart_controller.dart';

/// Icono del carrito con el número de unidades como badge.
///
/// Lo usa `AppShell` en la tab bar: es la única pieza del shell que pertenece
/// al carrito.
class CartTabBadge extends ConsumerWidget {
  const CartTabBadge({required this.icon, super.key});

  final IconData icon;

  /// Clave para localizar el badge en los tests.
  static const badgeKey = Key('cart_tab_badge');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(cartItemCountProvider);
    return Badge.count(
      key: badgeKey,
      count: count,
      isLabelVisible: count > 0,
      child: Icon(icon),
    );
  }
}
