import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/catalog/presentation/catalog_screen.dart';

import '../features/auth/support/auth_fakes.dart';

void main() {
  Widget buildApp({required FakeTokenStore tokenStore}) {
    return ProviderScope(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        sessionPreferencesProvider.overrideWithValue(FakeSessionPreferences()),
      ],
      child: const MobileApp(),
    );
  }

  testWidgets('sin sesión guardada arranca en el login', (tester) async {
    await tester.pumpWidget(buildApp(tokenStore: FakeTokenStore()));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
  });

  testWidgets('con token vigente entra directo al catálogo', (tester) async {
    final tokenStore = FakeTokenStore(
      fakeJwt(expiresAt: DateTime.now().add(const Duration(hours: 1))),
    );

    await tester.pumpWidget(buildApp(tokenStore: tokenStore));
    await tester.pumpAndSettle();

    expect(find.byType(CatalogScreen), findsOneWidget);
    expect(find.text('Iniciar sesión'), findsNothing);
  });

  testWidgets('con token expirado pide login de nuevo', (tester) async {
    final tokenStore = FakeTokenStore(
      fakeJwt(expiresAt: DateTime.now().subtract(const Duration(hours: 1))),
    );

    await tester.pumpWidget(buildApp(tokenStore: tokenStore));
    await tester.pumpAndSettle();

    expect(find.text('Iniciar sesión'), findsOneWidget);
    expect(tokenStore.token, isNull);
  });
}
