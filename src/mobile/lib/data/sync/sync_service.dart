import 'dart:async';

import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/pending_operation_types.dart';

import 'sync_status.dart';

/// Espera antes del reintento [attempt] (1 → 2 s, 2 → 4 s… tope 30 s).
Duration defaultSyncBackoff(int attempt) {
  const maxSeconds = 30;
  // Exponente acotado: el backoff nunca crece más allá del tope.
  final exponent = (attempt - 1).clamp(0, 5);
  final seconds = 2 * (1 << exponent);
  return Duration(seconds: seconds > maxSeconds ? maxSeconds : seconds);
}

/// Pausa inyectable entre reintentos; en tests se sustituye para no esperar.
typedef SyncDelay = Future<void> Function(Duration duration);

/// Política de backoff inyectable (los tests pueden fijar la suya).
typedef SyncBackoff = Duration Function(int attempt);

/// Sincronización de la cola de pendientes que consume la UI.
abstract class PendingSync {
  /// Último estado conocido.
  SyncStatus get currentStatus;

  /// Estado actual y cada cambio posterior.
  Stream<SyncStatus> get status;

  /// Fuerza un flush. Si ya hay uno en curso devuelve ese mismo futuro.
  ///
  /// [retryFailed] permite reintentar operaciones rechazadas antes: el flush
  /// manual del usuario lo hace y el automático al reconectar no.
  Future<void> syncNow({bool retryFailed = true});
}

/// Vacía `pending_operations` cuando hay conexión, con reintentos idempotentes.
///
/// - Escucha [ConnectivityService.changes] y al pasar a `online` sincroniza.
/// - Cada operación se reenvía con su misma `Idempotency-Key`: si el primer
///   envío sí llegó, el backend responde `200` con el pedido ya creado y la
///   pendiente se elimina sin duplicar nada.
/// - Error de red, timeout o 5xx: la operación se conserva y se reintenta con
///   backoff exponencial (2, 4, 8… 30 s).
/// - 4xx definitivo (salvo 408/429): se guarda el mensaje del servidor en
///   `last_error` y no se reintenta automáticamente.
/// - Un único flush a la vez.
class SyncService implements PendingSync {
  SyncService({
    required this._pendingOperations,
    required this._connectivity,
    required this._orderApi,
    SyncBackoff? backoff,
    SyncDelay? delay,
    this.sendTimeout = const Duration(seconds: 30),
  }) : _backoff = backoff ?? defaultSyncBackoff,
       _delay = delay ?? Future<void>.delayed;

  final PendingOperationDao _pendingOperations;
  final ConnectivityService _connectivity;
  final OrderApi _orderApi;
  final SyncBackoff _backoff;
  final SyncDelay _delay;

  /// Tiempo máximo que se espera al Gateway por cada operación.
  final Duration sendTimeout;

  final _statusController = StreamController<SyncStatus>.broadcast();

  /// Operaciones rechazadas definitivamente en esta ejecución. No hay columna
  /// de estado en `pending_operations`, así que el marcador vive en memoria:
  /// tras reiniciar la app se vuelven a intentar una vez.
  final Set<int> _failedIds = {};

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  StreamSubscription<List<PendingOperation>>? _pendingSubscription;
  Future<void>? _flush;

  bool _started = false;
  int _pending = 0;
  bool _syncing = false;
  Duration? _retryIn;
  String? _lastError;

  @override
  SyncStatus get currentStatus => SyncStatus(
    pending: _pending,
    failed: _failedIds.length,
    syncing: _syncing,
    retryIn: _retryIn,
    lastError: _lastError,
  );

  @override
  Stream<SyncStatus> get status async* {
    yield currentStatus;
    yield* _statusController.stream;
  }

  /// Empieza a escuchar conectividad y cola. Idempotente.
  ///
  /// Si ya hay conexión, sincroniza de inmediato; si no, fuerza una
  /// comprobación inicial porque el servicio de conectividad solo publica
  /// cambios.
  void start() {
    if (_started) return;
    _started = true;
    _connectivitySubscription = _connectivity.changes.listen(
      _onConnectivityChanged,
    );
    _pendingSubscription = _pendingOperations.watchPending().listen((
      operations,
    ) {
      _pending = operations.length;
      _publish();
    });
    if (_connectivity.current == ConnectionStatus.online) {
      _startAutomaticFlush();
    } else {
      // Un error de la comprobación inicial no debe escapar sin manejar.
      unawaited(
        _connectivity.checkNow().catchError(
          (Object _) => _connectivity.current,
        ),
      );
    }
  }

  /// Libera las suscripciones. Llamar al cerrar la app o en los tests.
  Future<void> dispose() async {
    _started = false;
    await _connectivitySubscription?.cancel();
    await _pendingSubscription?.cancel();
    await _statusController.close();
  }

  @override
  Future<void> syncNow({bool retryFailed = true}) =>
      _flushQueue(retryFailed: retryFailed);

  void _onConnectivityChanged(ConnectionStatus status) {
    if (status == ConnectionStatus.online) {
      _startAutomaticFlush();
    }
  }

  /// Flush disparado por la reconexión: no reintenta rechazos definitivos.
  void _startAutomaticFlush() {
    unawaited(
      _flushQueue(retryFailed: false).catchError((Object error) {
        // Un fallo inesperado no debe tumbar la app en segundo plano.
        _lastError = _messageOf(error);
        _publish();
      }),
    );
  }

  Future<void> _flushQueue({required bool retryFailed}) {
    // Un único flush a la vez: las llamadas concurrentes comparten el futuro.
    final running = _flush;
    if (running != null) return running;
    final flush = _drain(
      retryFailed: retryFailed,
    ).whenComplete(() => _flush = null);
    _flush = flush;
    return flush;
  }

  Future<void> _drain({required bool retryFailed}) async {
    if (retryFailed) _failedIds.clear();
    _syncing = true;
    _retryIn = null;
    _publish();
    var retryRound = 0;
    try {
      while (_connectivity.current == ConnectionStatus.online) {
        final operation = await _nextOperation();
        if (operation == null) break;
        final outcome = await _send(operation);
        switch (outcome) {
          case _Sent():
            retryRound = 0;
            _retryIn = null;
            // El backend confirmó (201 o 200 de replay): la pendiente sobra.
            await _pendingOperations.delete(operation.id!);
          case _Rejected(:final message):
            retryRound = 0;
            // Rechazo definitivo: se conserva con el mensaje del servidor y
            // deja de reintentarse automáticamente.
            await _pendingOperations.markAttempt(operation.id!, error: message);
            _failedIds.add(operation.id!);
            _lastError = message;
            _publish();
          case _Retryable(:final message):
            retryRound++;
            await _pendingOperations.markAttempt(operation.id!, error: message);
            _lastError = message;
            _retryIn = _backoff(retryRound);
            _publish();
            await _delay(_retryIn!);
            if (_connectivity.current != ConnectionStatus.online) {
              // Se perdió la conexión durante la espera: la operación queda
              // en cola para la próxima reconexión.
              _retryIn = null;
              break;
            }
        }
      }
    } finally {
      _syncing = false;
      _retryIn = null;
      _publish();
    }
  }

  /// Primera operación FIFO que no esté marcada como fallida definitiva.
  Future<PendingOperation?> _nextOperation() async {
    for (final operation in await _pendingOperations.listPending()) {
      if (!_failedIds.contains(operation.id)) return operation;
    }
    return null;
  }

  /// Reenvía [operation] con su misma clave de idempotencia y clasifica el
  /// resultado: enviada, reintentable o rechazada definitivamente.
  Future<_SendOutcome> _send(PendingOperation operation) async {
    if (operation.type != PendingOperationType.createOrder) {
      return _Rejected('Tipo de operación desconocido: ${operation.type}.');
    }
    final payload = operation.payloadJson;
    final productCode = payload?['productCode'];
    final quantity = payload?['quantity'];
    if (payload == null ||
        productCode is! String ||
        productCode.isEmpty ||
        quantity is! int ||
        quantity <= 0) {
      return const _Rejected(
        'La operación pendiente no tiene un pedido válido.',
      );
    }

    final command = CreateOrderCommand(
      productCode: productCode,
      quantity: quantity,
      customerName: payload['customerName'] as String?,
      customerEmail: payload['customerEmail'] as String?,
    );
    try {
      await _orderApi
          .createOrder(command, idempotencyKey: operation.idempotencyKey)
          .timeout(sendTimeout);
      return const _Sent();
    } on RejectedException catch (error) {
      // 408/429 son reintentables; el resto de 4xx es un rechazo definitivo.
      if (error.statusCode == 408 || error.statusCode == 429) {
        return _Retryable(error.message);
      }
      return _Rejected(error.message);
    } on UnauthorizedException catch (error) {
      // La sesión no es válida: reintentar no cambia la respuesta.
      return _Rejected(error.message);
    } on AppException catch (error) {
      // Red, timeout o 5xx: resultado remoto desconocido. Se reintenta con la
      // misma clave para que el backend no duplique el pedido.
      return _Retryable(error.message);
    } on TimeoutException {
      return const _Retryable('La conexión tardó demasiado. Se reintentará.');
    }
  }

  void _publish() {
    if (_statusController.isClosed) return;
    _statusController.add(currentStatus);
  }

  static String _messageOf(Object error) =>
      error is AppException ? error.message : error.toString();
}

/// Resultado de intentar enviar una operación pendiente.
sealed class _SendOutcome {
  const _SendOutcome();
}

/// El backend confirmó el pedido (creado o replay idempotente).
class _Sent extends _SendOutcome {
  const _Sent();
}

/// Fallo transitorio (red, timeout o 5xx): se conserva y se reintenta.
class _Retryable extends _SendOutcome {
  const _Retryable(this.message);

  final String message;
}

/// Rechazo definitivo del servidor (4xx): no se reintenta solo.
class _Rejected extends _SendOutcome {
  const _Rejected(this.message);

  final String message;
}
