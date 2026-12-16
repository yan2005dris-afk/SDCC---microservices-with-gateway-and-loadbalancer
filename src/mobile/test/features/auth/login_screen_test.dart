import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_session.dart';
import 'package:sdcc_mobile/features/auth/presentation/login_screen.dart';

import 'support/auth_fakes.dart';

void main() {
  late FakeTokenStore tokenStore;
  late FakeAuthApi api;
  late FakeSessionCleaner cleaner;
  late FakeSessionPreferences preferences;

  setUp(() {
    tokenStore = FakeTokenStore();
    api = FakeAuthApi();
    cleaner = FakeSessionCleaner();
    preferences = FakeSessionPreferences();
  });

  Widget buildApp() {
    return ProviderScope(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        authApiProvider.overrideWithValue(api),
        sessionCleanerProvider.overrideWithValue(cleaner),
        sessionPreferencesProvider.overrideWithValue(preferences),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const LoginScreen()),
    );
  }

  Future<void> fillCredentials(
    WidgetTester tester, {
    String email = 'demo@sdcc.local',
    String password = 'secreto',
  }) async {
    await tester.enterText(find.byKey(const Key('login_email_field')), email);
    await tester.enterText(
      find.byKey(const Key('login_password_field')),
      password,
    );
  }

  testWidgets('valida los campos antes de llamar al backend', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('Escribe tu correo electrónico.'), findsOneWidget);
    expect(find.text('Escribe tu contraseña.'), findsOneWidget);
    expect(api.loginCalls, 0);
  });

  testWidgets('rechaza un correo con formato inválido', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await fillCredentials(tester, email: 'sin-arroba');
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.text('El correo no parece válido.'), findsOneWidget);
    expect(api.loginCalls, 0);
  });

  testWidgets('muestra carga mientras el login está en curso', (tester) async {
    api.pendingLogin = Completer<AuthSession>();
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await fillCredentials(tester);
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pump();

    expect(find.byKey(const Key('login_loading_indicator')), findsOneWidget);
    expect(find.text('Entrar'), findsNothing);
    expect(api.loginCalls, 1);

    api.pendingLogin!.complete(fakeSession());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_loading_indicator')), findsNothing);
  });

  testWidgets('muestra el error accionable y deja reintentar', (tester) async {
    api.loginError = const RejectedException(
      'Correo o contraseña incorrectos. Verifica tus datos.',
      statusCode: 401,
    );
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await fillCredentials(tester);
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_error_message')), findsOneWidget);
    expect(
      find.text('Correo o contraseña incorrectos. Verifica tus datos.'),
      findsOneWidget,
    );
    expect(find.text('Entrar'), findsOneWidget);
    expect(tokenStore.token, isNull);
  });

  testWidgets('guarda la sesión cuando el login tiene éxito', (tester) async {
    final session = fakeSession();
    api.loginResult = session;
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await fillCredentials(tester);
    await tester.tap(find.byKey(const Key('login_submit_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('login_error_message')), findsNothing);
    expect(tokenStore.token, session.token);
    expect(preferences.user, session.user);
  });

  testWidgets('Enter en la contraseña envía el formulario', (tester) async {
    api.loginResult = fakeSession();
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    await fillCredentials(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(api.loginCalls, 1);
  });

  testWidgets('el botón de visibilidad alterna la contraseña', (tester) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();

    TextField passwordField() => tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('login_password_field')),
        matching: find.byType(TextField),
      ),
    );

    expect(passwordField().obscureText, isTrue);

    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pump();
    expect(passwordField().obscureText, isFalse);

    await tester.tap(find.byTooltip('Ocultar contraseña'));
    await tester.pump();
    expect(passwordField().obscureText, isTrue);
  });
}
