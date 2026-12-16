import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/data/auth_api.dart';
import 'package:sdcc_mobile/features/auth/data/session_cleaner.dart';
import 'package:sdcc_mobile/features/auth/data/session_preferences.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_session.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';

/// JWT de prueba: la app solo lee el payload (`sub`, `email` y `exp`).
String fakeJwt({
  required DateTime expiresAt,
  String email = 'demo@sdcc.local',
  String subject = '1',
}) {
  String encode(Map<String, Object?> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
  final header = encode({'alg': 'HS256', 'typ': 'JWT'});
  final payload = encode({
    'sub': subject,
    'email': email,
    'exp': expiresAt.toUtc().millisecondsSinceEpoch ~/ 1000,
  });
  return '$header.$payload.firma-de-prueba';
}

class FakeTokenStore implements TokenStore {
  FakeTokenStore([this.token]);

  String? token;
  int writes = 0;
  int clears = 0;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async {
    token = value;
    writes++;
  }

  @override
  Future<void> clear() async {
    token = null;
    clears++;
  }
}

class FakeAuthApi implements AuthApi {
  AuthSession? loginResult;
  AuthUser? meResult;
  Object? loginError;
  Object? meError;
  Object? logoutError;

  /// Si se define, el login espera a que se complete (prueba de carga).
  Completer<AuthSession>? pendingLogin;

  int loginCalls = 0;
  int meCalls = 0;
  int logoutCalls = 0;
  String? lastEmail;
  String? lastPassword;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    loginCalls++;
    lastEmail = email;
    lastPassword = password;
    final pending = pendingLogin;
    if (pending != null) return pending.future;
    final error = loginError;
    if (error != null) throw error;
    final result = loginResult;
    if (result == null) {
      throw StateError('Falta loginResult en FakeAuthApi');
    }
    return result;
  }

  @override
  Future<AuthUser> me() async {
    meCalls++;
    final error = meError;
    if (error != null) throw error;
    final result = meResult;
    if (result == null) throw StateError('Falta meResult en FakeAuthApi');
    return result;
  }

  @override
  Future<void> logout() async {
    logoutCalls++;
    final error = logoutError;
    if (error != null) throw error;
  }
}

class FakeSessionCleaner implements SessionCleaner {
  int clearCalls = 0;
  Object? error;

  /// Si se define, la limpieza espera a que se complete (prueba de concurrencia).
  Completer<void>? pending;

  @override
  Future<void> clear() async {
    clearCalls++;
    final blocker = pending;
    if (blocker != null) await blocker.future;
    final failure = error;
    if (failure != null) throw failure;
  }
}

class FakeSessionPreferences implements SessionPreferences {
  FakeSessionPreferences({this.user, this.email});

  AuthUser? user;
  String? email;
  int saveCalls = 0;
  int clearCalls = 0;

  @override
  Future<AuthUser?> readUser() async => user;

  @override
  Future<String?> readEmail() async => email;

  @override
  Future<void> saveUser(AuthUser value) async {
    user = value;
    email = value.email;
    saveCalls++;
  }

  @override
  Future<void> clear() async {
    user = null;
    email = null;
    clearCalls++;
  }
}

/// Controlador de auth con estado fijo, para tests de widgets/router que no
/// quieren montar token, preferencias ni base de datos.
class FakeAuthController extends AuthController {
  FakeAuthController(this.initialUser);

  final AuthUser? initialUser;

  @override
  Future<AuthUser?> build() async => initialUser;

  @override
  Future<void> login({required String email, required String password}) async {}

  @override
  Future<void> logout() async => state = const AsyncData(null);

  @override
  Future<void> forceLogout() async => state = const AsyncData(null);
}

/// Sesión de prueba con un token vigente por defecto.
AuthSession fakeSession({
  DateTime? expiresAt,
  AuthUser user = const AuthUser(
    id: '1',
    email: 'demo@sdcc.local',
    displayName: 'Usuario Demo',
  ),
}) {
  final expiry = expiresAt ?? DateTime.now().add(const Duration(hours: 8));
  return AuthSession(
    token: fakeJwt(expiresAt: expiry, email: user.email),
    expiresAt: expiry,
    user: user,
  );
}
