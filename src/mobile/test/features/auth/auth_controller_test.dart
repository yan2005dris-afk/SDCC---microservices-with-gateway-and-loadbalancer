import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';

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

  ProviderContainer createContainer() {
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokenStore),
        authApiProvider.overrideWithValue(api),
        sessionCleanerProvider.overrideWithValue(cleaner),
        sessionPreferencesProvider.overrideWithValue(preferences),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('restauración de sesión', () {
    test('sin token no hay sesión', () async {
      final container = createContainer();

      final user = await container.read(authControllerProvider.future);

      expect(user, isNull);
      expect(api.loginCalls, 0);
    });

    test('con token vigente entra directo y sin red', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      preferences.user = const AuthUser(
        id: '1',
        email: 'demo@sdcc.local',
        displayName: 'Usuario Demo',
      );
      preferences.email = 'demo@sdcc.local';
      final container = createContainer();

      final user = await container.read(authControllerProvider.future);

      expect(user?.displayName, 'Usuario Demo');
      expect(api.loginCalls, 0);
      expect(api.meCalls, 0);
      expect(tokenStore.token, isNotNull);
    });

    test('sin usuario cacheado reconstruye el usuario del JWT', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      final container = createContainer();

      final user = await container.read(authControllerProvider.future);

      expect(user?.email, 'demo@sdcc.local');
      expect(user?.id, '1');
    });

    test('con token expirado descarta el token y no entra', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      final container = createContainer();

      final user = await container.read(authControllerProvider.future);

      expect(user, isNull);
      expect(tokenStore.token, isNull);
      expect(tokenStore.clears, 1);
    });

    test('con token ilegible descarta el token y no entra', () async {
      tokenStore.token = 'esto-no-es-un-jwt';
      final container = createContainer();

      final user = await container.read(authControllerProvider.future);

      expect(user, isNull);
      expect(tokenStore.token, isNull);
    });
  });

  group('login', () {
    test('guarda token y usuario cuando el backend acepta', () async {
      final container = createContainer();
      await container.read(authControllerProvider.future);
      final session = fakeSession();
      api.loginResult = session;

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'demo@sdcc.local', password: 'secreto');

      final state = container.read(authControllerProvider);
      expect(state.value, session.user);
      expect(tokenStore.token, session.token);
      expect(preferences.user, session.user);
      expect(api.lastPassword, 'secreto');
    });

    test('deja el error accionable en el estado y no guarda nada', () async {
      final container = createContainer();
      await container.read(authControllerProvider.future);
      api.loginError = const RejectedException(
        'Correo o contraseña incorrectos.',
        statusCode: 401,
      );

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'demo@sdcc.local', password: 'mala');

      final state = container.read(authControllerProvider);
      expect(state.hasError, isTrue);
      expect(
        (state.error! as RejectedException).message,
        'Correo o contraseña incorrectos.',
      );
      expect(tokenStore.writes, 0);
      expect(preferences.saveCalls, 0);
    });

    test('si el usuario cacheado es otro, limpia antes de guardar', () async {
      preferences.email = 'otro@sdcc.local';
      final container = createContainer();
      await container.read(authControllerProvider.future);
      api.loginResult = fakeSession();

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'demo@sdcc.local', password: 'secreto');

      expect(cleaner.clearCalls, 1);
      expect(tokenStore.token, isNotNull);
    });

    test('si es el mismo usuario no borra sus datos', () async {
      preferences.email = 'demo@sdcc.local';
      final container = createContainer();
      await container.read(authControllerProvider.future);
      api.loginResult = fakeSession();

      await container
          .read(authControllerProvider.notifier)
          .login(email: 'demo@sdcc.local', password: 'secreto');

      expect(cleaner.clearCalls, 0);
    });
  });

  group('logout', () {
    test('avisa al backend y limpia el dispositivo', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      final container = createContainer();
      await container.read(authControllerProvider.future);

      await container.read(authControllerProvider.notifier).logout();

      expect(api.logoutCalls, 1);
      expect(cleaner.clearCalls, 1);
      expect(container.read(authControllerProvider).value, isNull);
    });

    test('sin red cierra la sesión igual', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      api.logoutError = const NetworkException();
      final container = createContainer();
      await container.read(authControllerProvider.future);

      await container.read(authControllerProvider.notifier).logout();

      expect(cleaner.clearCalls, 1);
      expect(container.read(authControllerProvider).value, isNull);
    });

    test('un 401 de la red fuerza el cierre de sesión', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      final container = createContainer();
      await container.read(authControllerProvider.future);

      container.read(sessionExpiryProvider).notifyExpired();
      await pumpEventQueue();

      expect(cleaner.clearCalls, 1);
      expect(container.read(authControllerProvider).value, isNull);
    });

    test('varios 401 mientras limpia solo disparan una limpieza', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      final container = createContainer();
      await container.read(authControllerProvider.future);
      cleaner.pending = Completer<void>();

      final expiry = container.read(sessionExpiryProvider);
      expiry.notifyExpired();
      expiry.notifyExpired();
      expiry.notifyExpired();
      await pumpEventQueue();

      expect(cleaner.clearCalls, 1);

      cleaner.pending!.complete();
      await pumpEventQueue();
      expect(container.read(authControllerProvider).value, isNull);
    });

    test('forceLogout limpia el dispositivo sin llamar al backend', () async {
      tokenStore.token = fakeJwt(
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      );
      final container = createContainer();
      await container.read(authControllerProvider.future);

      await container.read(authControllerProvider.notifier).forceLogout();

      expect(api.logoutCalls, 0);
      expect(cleaner.clearCalls, 1);
      expect(container.read(authControllerProvider).value, isNull);
    });
  });
}
