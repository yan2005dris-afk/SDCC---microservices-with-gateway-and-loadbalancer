import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';
import 'package:sdcc_mobile/features/profile/application/profile_providers.dart';
import 'package:sdcc_mobile/features/profile/presentation/profile_screen.dart';

import 'support/profile_fakes.dart';

const _user = AuthUser(
  id: '1',
  email: 'demo@sdcc.local',
  displayName: 'Usuario Demo',
);

void main() {
  late FakeConnectivityService connectivity;
  late FakeAuthController auth;
  late StreamController<Map<String, DateTime>> syncController;
  late StreamController<int> pendingController;

  setUp(() {
    connectivity = FakeConnectivityService();
    auth = FakeAuthController(_user);
    syncController = StreamController<Map<String, DateTime>>.broadcast();
    pendingController = StreamController<int>.broadcast();
  });

  tearDown(() async {
    await connectivity.dispose();
    await syncController.close();
    await pendingController.close();
  });

  Widget buildScreen() {
    return ProviderScope(
      overrides: [
        connectivityServiceProvider.overrideWithValue(connectivity),
        authControllerProvider.overrideWith(() => auth),
        lastSyncByResourceProvider.overrideWith((ref) => syncController.stream),
        pendingOperationsCountProvider.overrideWith(
          (ref) => pendingController.stream,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: ProfileScreen()),
      ),
    );
  }

  testWidgets('muestra los datos del usuario de la sesión', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_user_name')), findsOneWidget);
    expect(find.text('Usuario Demo'), findsOneWidget);
    expect(find.text('demo@sdcc.local'), findsOneWidget);
  });

  testWidgets('sin sesión muestra el aviso y no el perfil', (tester) async {
    auth = FakeAuthController(null);
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('No hay una sesión activa.'), findsOneWidget);
    expect(find.byKey(const Key('profile_user_name')), findsNothing);
    expect(find.byKey(const Key('profile_logout_button')), findsNothing);
  });

  testWidgets('muestra la conectividad y se actualiza con el stream', (
    tester,
  ) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    expect(find.text('En línea'), findsOneWidget);
    expect(connectivity.checks, 1);

    connectivity.emit(ConnectionStatus.offlineDevice);
    await tester.pumpAndSettle();

    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('En línea'), findsNothing);

    connectivity.emit(ConnectionStatus.backendUnavailable);
    await tester.pumpAndSettle();

    expect(find.text('Servidor no disponible'), findsOneWidget);
  });

  testWidgets('muestra última sincronización y pendientes desde los streams', (
    tester,
  ) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    // Sin datos: los recursos conocidos aparecen como «Nunca».
    expect(find.text('Nunca'), findsNWidgets(3));
    expect(find.text('Consultando pendientes…'), findsOneWidget);

    syncController.add({'products': DateTime(2026, 1, 2, 3, 4)});
    pendingController.add(3);
    await tester.pumpAndSettle();

    expect(find.text('02/01/2026 03:04'), findsOneWidget);
    expect(find.text('Nunca'), findsNWidgets(2));
    expect(find.text('3 operaciones pendientes'), findsOneWidget);

    syncController.add({
      'products': DateTime(2026, 1, 2, 3, 4),
      'orders': DateTime(2026, 2, 3, 4, 5),
    });
    pendingController.add(0);
    await tester.pumpAndSettle();

    expect(find.text('03/02/2026 04:05'), findsOneWidget);
    expect(find.text('Nunca'), findsOneWidget); // solo sagas
    expect(find.text('Sin operaciones pendientes'), findsOneWidget);
  });

  testWidgets('reserva el botón de sincronizar para la #61', (tester) async {
    await tester.pumpWidget(buildScreen());
    await tester.pumpAndSettle();

    final button = tester.widget<OutlinedButton>(
      find.byKey(const Key('profile_sync_now_button')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('el logout cierra la sesión y vuelve a /login', (tester) async {
    final container = ProviderContainer(
      overrides: [
        connectivityServiceProvider.overrideWithValue(connectivity),
        authControllerProvider.overrideWith(() => auth),
        lastSyncByResourceProvider.overrideWith((ref) => syncController.stream),
        pendingOperationsCountProvider.overrideWith(
          (ref) => pendingController.stream,
        ),
      ],
    );
    addTearDown(container.dispose);

    // El router real se refresca al cambiar la sesión; aquí se replica con un
    // contador para no montar toda la app en el test del perfil.
    final refresh = ValueNotifier<int>(0);
    addTearDown(refresh.dispose);
    final subscription = container.listen(
      authControllerProvider,
      (_, __) => refresh.value++,
    );
    addTearDown(subscription.close);

    final router = GoRouter(
      initialLocation: '/profile',
      refreshListenable: refresh,
      redirect: (context, state) {
        final session = container.read(authControllerProvider);
        if (session.isLoading && !session.hasValue) return null;
        final signedIn = session.value != null;
        final atLogin = state.matchedLocation == '/login';
        if (!signedIn) return atLogin ? null : '/login';
        return atLogin ? '/profile' : null;
      },
      routes: [
        GoRoute(
          path: '/profile',
          builder: (context, state) => const Scaffold(body: ProfileScreen()),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) =>
              const Scaffold(body: Text('login-screen')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ProfileScreen), findsOneWidget);

    final logoutButton = find.byKey(const Key('profile_logout_button'));
    await tester.ensureVisible(logoutButton);
    await tester.pumpAndSettle();
    await tester.tap(logoutButton);
    await tester.pumpAndSettle();

    expect(auth.logoutCalls, 1);
    expect(find.text('login-screen'), findsOneWidget);
  });
}
