import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/sync/sync_service.dart';
import 'package:sdcc_mobile/data/sync/sync_status.dart';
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

/// Sincronizador controlable: registra los flush manuales y puede retenerlos.
class FakePendingSync implements PendingSync {
  final _controller = StreamController<SyncStatus>.broadcast();
  SyncStatus _status = const SyncStatus();
  Completer<void>? _hold;

  /// Veces que la UI pidió un flush manual.
  int syncCalls = 0;

  /// Error que queda publicado al terminar el próximo flush.
  String? errorAfterSync;

  @override
  SyncStatus get currentStatus => _status;

  @override
  Stream<SyncStatus> get status => _controller.stream;

  /// Mantiene el flush en curso hasta [release].
  void hold() => _hold = Completer<void>();

  void release() {
    final hold = _hold;
    _hold = null;
    hold?.complete();
  }

  @override
  Future<void> syncNow({bool retryFailed = true}) async {
    syncCalls++;
    _status = const SyncStatus(syncing: true);
    _controller.add(_status);
    await _hold?.future;
    _status = SyncStatus(lastError: errorAfterSync);
    _controller.add(_status);
  }

  Future<void> dispose() => _controller.close();
}
