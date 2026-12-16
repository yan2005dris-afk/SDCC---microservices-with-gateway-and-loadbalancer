import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';
import 'package:sdcc_mobile/features/cart/domain/cart.dart';
import 'package:sdcc_mobile/features/cart/presentation/cart_tab_badge.dart';

import 'support/cart_fakes.dart';

void main() {
  Widget buildBadge(Cart saved) {
    return ProviderScope(
      overrides: [
        cartStorageProvider.overrideWithValue(FakeCartStorage(saved)),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: CartTabBadge(icon: Icons.shopping_cart_outlined),
        ),
      ),
    );
  }

  Badge badgeOf(WidgetTester tester) =>
      tester.widget<Badge>(find.byKey(CartTabBadge.badgeKey));

  testWidgets('sin artículos el badge está oculto', (tester) async {
    await tester.pumpWidget(buildBadge(const Cart()));
    await tester.pumpAndSettle();

    expect(badgeOf(tester).isLabelVisible, isFalse);
  });

  testWidgets('muestra el total de unidades del carrito', (tester) async {
    await tester.pumpWidget(buildBadge(sampleCart()));
    await tester.pumpAndSettle();

    final badge = badgeOf(tester);
    expect(badge.isLabelVisible, isTrue);
    expect((badge.label! as Text).data, '3');
  });
}
