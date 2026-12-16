import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';

import '../data/auth_api.dart';
import '../data/session_cleaner.dart';
import '../data/session_preferences.dart';
import '../domain/auth_session.dart';
import '../domain/auth_user.dart';
import '../domain/jwt_claims.dart';

/// Preferencias no sensibles de la sesión (usuario cacheado para modo offline).
final sessionPreferencesProvider = Provider<SessionPreferences>(
  (ref) => SharedPreferencesSessionPreferences(),
);

/// Cliente de `auth-service` sobre el dio compartido.
final authApiProvider = Provider<AuthApi>(
  (ref) => HttpAuthApi(ref.watch(dioProvider)),
);

/// Borrado de la sesión local (token, preferencias y tablas).
final sessionCleanerProvider = Provider<SessionCleaner>((ref) {
  return LocalSessionCleaner(
    tokenStore: ref.watch(tokenStoreProvider),
    database: ref.watch(appDatabaseProvider),
    preferences: ref.watch(sessionPreferencesProvider),
  );
});

/// Sesión de la app: usuario autenticado, o `null` si no hay sesión.
final authControllerProvider = AsyncNotifierProvider<AuthController, AuthUser?>(
  AuthController.new,
);

/// Sesión de la app: restauración al arrancar, login y logout.
///
/// El `AsyncLoading` inicial es la restauración del token; un `AsyncError`
/// corresponde al último intento de login (su mensaje ya es mostrable).
class AuthController extends AsyncNotifier<AuthUser?> {
  /// Evita dos cierres de sesión concurrentes (varios 401 a la vez).
  bool _endingSession = false;

  @override
  Future<AuthUser?> build() async {
    // Un 401 de la capa de red se publica aquí y fuerza el cierre de sesión.
    final expiry = ref.watch(sessionExpiryProvider);
    final subscription = expiry.events.listen((_) {
      // El evento no debe romper el stream si la limpieza falla.
      unawaited(_endSession().catchError((Object _) {}));
    });
    ref.onDispose(subscription.cancel);
    return _restoreSession();
  }

  /// Restaura la sesión sin red: basta con que el JWT no esté expirado.
  Future<AuthUser?> _restoreSession() async {
    final tokenStore = ref.read(tokenStoreProvider);
    final token = await tokenStore.read();
    if (token == null) return null;

    final claims = JwtClaims.decode(token);
    if (claims == null || claims.isExpired(DateTime.now())) {
      // Token ilegible o vencido: no se puede entrar. Se descarta solo el
      // token; los datos locales se limpian en el próximo login/logout.
      await tokenStore.clear();
      return null;
    }

    // El usuario cacheado permite mostrar el nombre real sin red.
    final cached = await ref.read(sessionPreferencesProvider).readUser();
    if (cached != null && cached.email == claims.email) return cached;
    return claims.toUser();
  }

  /// Autentica contra `auth-service` y guarda la sesión.
  Future<void> login({required String email, required String password}) async {
    if (state.isLoading) return;
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final session = await ref
          .read(authApiProvider)
          .login(email: email, password: password);
      await _storeSession(session);
      return session.user;
    });
  }

  Future<void> _storeSession(AuthSession session) async {
    final preferences = ref.read(sessionPreferencesProvider);
    final previousEmail = await preferences.readEmail();
    if (previousEmail != null && previousEmail != session.user.email) {
      // Otro usuario en el mismo dispositivo: no puede ver datos del anterior.
      await ref.read(sessionCleanerProvider).clear();
    }
    await ref.read(tokenStoreProvider).write(session.token);
    await preferences.saveUser(session.user);
  }

  /// Cierra la sesión: avisa al backend (best effort) y limpia el dispositivo.
  Future<void> logout() async {
    try {
      await ref.read(authApiProvider).logout();
    } on Exception {
      // Sin red o error del servidor: el cierre local es lo que importa.
    }
    await _endSession();
  }

  /// Cierre forzado por un 401, sin llamada de red.
  Future<void> forceLogout() => _endSession();

  Future<void> _endSession() async {
    if (_endingSession) return;
    _endingSession = true;
    try {
      await ref.read(sessionCleanerProvider).clear();
    } finally {
      _endingSession = false;
      if (ref.mounted) {
        state = const AsyncData(null);
      }
    }
  }
}
