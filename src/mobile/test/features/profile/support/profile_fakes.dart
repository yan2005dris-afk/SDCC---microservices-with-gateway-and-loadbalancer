import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/features/auth/application/auth_controller.dart';
import 'package:sdcc_mobile/features/auth/domain/auth_user.dart';

/// Servicio de conectividad controlable: cada test decide qué estado emitir.
class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({ConnectionStatus initial = ConnectionStatus.online})
    : _current = initial;

  ConnectionStatus _current;
  final _changes = StreamController<ConnectionStatus>.broadcast();

  /// Veces que la pantalla pidió una comprobación al abrirse.
  int checks = 0;

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _changes.stream;

  @override
  Future<ConnectionStatus> checkNow() async {
    checks++;
    return _current;
  }

  /// Simula un cambio de red o del backend.
  void emit(ConnectionStatus status) {
    _current = status;
    _changes.add(status);
  }

  Future<void> dispose() => _changes.close();
}

/// [AuthController] con usuario fijo y cierre de sesión observable.
class FakeAuthController extends AuthController {
  FakeAuthController(this.user);

  AuthUser? user;
  int logoutCalls = 0;

  @override
  Future<AuthUser?> build() async => user;

  @override
  Future<void> login({required String email, required String password}) async {}

  @override
  Future<void> logout() async {
    logoutCalls++;
    user = null;
    state = const AsyncData(null);
  }

  @override
  Future<void> forceLogout() async => state = const AsyncData(null);
}
