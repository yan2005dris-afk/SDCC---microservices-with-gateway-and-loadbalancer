import 'dart:async';

import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';

import 'pending_operation_handler.dart';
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

/// Reloj inyectable: los tests fijan la hora para probar `next_retry_at`.
typedef SyncClock = DateTime Function();

/// Vacía `pending_operations` cuando hay conexión, con reintentos idempotentes.
///
/// - Escucha [ConnectivityService.changes] y al pasar a `online` sincroniza.
/// - Es genérico: el envío de cada tipo lo hace su [PendingOperationHandler]
///   (registro por `type`); el motor solo decide orden, reintento y espera.
/// - Cada operación se reenvía con su misma `Idempotency-Key`: si el primer
///   envío sí llegó, el backend responde `200` con el pedido ya creado y la
///   pendiente se elimina sin duplicar nada.
/// - Error de red, timeout o 5xx: la operación se conserva, se guarda
///   `next_retry_at` y se reintenta con backoff exponencial (2, 4, 8… 30 s)
///   según sus intentos acumulados, también tras reiniciar la app.
/// - 4xx definitivo (salvo 408/429): pasa a `status = failed` con el mensaje
///   del servidor y no se reintenta sola; el usuario la restaura o la
///   descarta, o fuerza el reintento con «Sincronizar ahora».
/// - Un único flush a la vez.
class SyncService implements PendingSync {
  SyncService({
    required this._pendingOperations,
    required this._connectivity,
    required Iterable<PendingOperationHandler> handlers,
    SyncBackoff? backoff,
    SyncDelay? delay,
    SyncClock? clock,
    this._logger = const SilentLogger(),
    this.sendTimeout = const Duration(seconds: 30),
  }) : _handlers = {for (final handler in handlers) handler.type: handler},
       _backoff = backoff ?? defaultSyncBackoff,
       _delay = delay ?? Future<void>.delayed,
       _clock = clock ?? DateTime.now;

  final PendingOperationDao _pendingOperations;
  final ConnectivityService _connectivity;
  final Map<String, PendingOperationHandler> _handlers;
  final SyncBackoff _backoff;
  final SyncDelay _delay;
  final SyncClock _clock;
  final AppLogger _logger;

  /// Tiempo máximo que se espera al Gateway por cada operación.
  final Duration sendTimeout;

  final _statusController = StreamController<SyncStatus>.broadcast();

  StreamSubscription<ConnectionStatus>? _connectivitySubscription;
  StreamSubscription<List<PendingOperation>>? _pendingSubscription;
  Future<void>? _flush;

  bool _started = false;
  int _pending = 0;
  int _failed = 0;
  bool _syncing = false;
  Duration? _retryIn;
  String? _lastError;

  @override
  SyncStatus get currentStatus => SyncStatus(
    pending: _pending,
    failed: _failed,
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
    _pendingSubscription = _pendingOperations.watchPending().listen(
      _updateCounts,
    );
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

  /// Flush disparado por la reconexión: no reintenta rechazos definitivos y
  /// respeta `next_retry_at`.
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
    // El flush manual devuelve las rechazadas a la cola y salta las esperas.
    if (retryFailed) await _pendingOperations.resetForManualRetry();
    _syncing = true;
    _retryIn = null;
    _publish();
    // Operación que toca reenviar ya, sin mirar su `next_retry_at`: la que
    // acaba de cumplir su espera dentro de este mismo flush.
    PendingOperation? retryNow;
    var sent = 0;
    var rejected = 0;
    try {
      // Contadores al día desde la base aunque no se envíe nada (p. ej. si la
      // cola solo tiene rechazadas tras reiniciar la app). Dentro del `try`:
      // si la lectura falla, el `finally` igual cierra el estado `syncing`.
      await _refreshCounts();
      while (_connectivity.current == ConnectionStatus.online) {
        final operation = retryNow ?? await _nextOperation();
        retryNow = null;
        if (operation == null) break;
        final outcome = await _send(operation);
        switch (outcome) {
          case _Sent():
            _retryIn = null;
            // El backend confirmó (201 o 200 de replay): la pendiente sobra.
            await _pendingOperations.delete(operation.id!);
            sent++;
            _logger.log(
              'sync.sent',
              fields: {
                'type': operation.type,
                'attempt': operation.attempts + 1,
              },
            );
          case _Rejected(:final message):
            // Rechazo definitivo: se conserva como `failed` con el mensaje
            // del servidor y deja de reintentarse automáticamente.
            await _pendingOperations.markFailed(operation.id!, error: message);
            _lastError = message;
            rejected++;
            // Sin el mensaje: puede citar datos del pedido.
            _logger.log(
              'sync.rejected',
              level: LogLevel.error,
              fields: {
                'type': operation.type,
                'attempt': operation.attempts + 1,
              },
            );
          case _Retryable(:final message):
            final wait = _backoff(operation.attempts + 1);
            await _pendingOperations.markRetry(
              operation.id!,
              error: message,
              nextRetryAt: _clock().add(wait),
            );
            _lastError = message;
            _retryIn = wait;
            _logger.log(
              'sync.retry',
              level: LogLevel.warning,
              fields: {
                'type': operation.type,
                'attempt': operation.attempts + 1,
                'waitMs': wait,
              },
            );
            await _refreshCounts();
            await _delay(wait);
            _retryIn = null;
            if (_connectivity.current != ConnectionStatus.online) {
              // Se perdió la conexión durante la espera: la operación queda
              // en cola (con su `next_retry_at`) para la próxima reconexión.
              break;
            }
            // Se reintenta la misma en FIFO estricto, con sus intentos al día.
            retryNow = await _pendingOperations.findById(operation.id!);
        }
        await _refreshCounts();
      }
    } finally {
      _syncing = false;
      _retryIn = null;
      _publish();
      if (sent > 0 || rejected > 0) {
        _logger.log(
          'sync.flush',
          fields: {
            'trigger': retryFailed ? 'manual' : 'auto',
            'sent': sent,
            'rejected': rejected,
            'pending': _pending,
          },
        );
      }
    }
  }

  /// Primera operación FIFO lista para enviar.
  ///
  /// Si todas las pendientes tienen un reintento programado en el futuro (por
  /// ejemplo, tras reiniciar la app), espera a la más próxima.
  Future<PendingOperation?> _nextOperation() async {
    final queue = [
      for (final operation in await _pendingOperations.listPending())
        if (!operation.isFailed) operation,
    ];
    if (queue.isEmpty) return null;
    final now = _clock();
    for (final operation in queue) {
      if (operation.isDueAt(now)) return operation;
    }
    final earliest = queue.reduce(
      (a, b) => a.nextRetryAt!.isBefore(b.nextRetryAt!) ? a : b,
    );
    _retryIn = earliest.nextRetryAt!.difference(now);
    _publish();
    await _delay(_retryIn!);
    _retryIn = null;
    if (_connectivity.current != ConnectionStatus.online) return null;
    return _pendingOperations.findById(earliest.id!);
  }

  /// Reenvía [operation] con el manejador de su tipo y clasifica el
  /// resultado: enviada, reintentable o rechazada definitivamente.
  Future<_SendOutcome> _send(PendingOperation operation) async {
    final handler = _handlers[operation.type];
    if (handler == null) {
      return _Rejected('Tipo de operación desconocido: ${operation.type}.');
    }
    try {
      await handler.send(operation).timeout(sendTimeout);
      return const _Sent();
    } on InvalidPendingOperation catch (error) {
      return _Rejected(error.message);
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

  /// Relee la cola para que el estado publicado no espere al stream.
  Future<void> _refreshCounts() async =>
      _updateCounts(await _pendingOperations.listPending());

  void _updateCounts(List<PendingOperation> operations) {
    _pending = operations.length;
    _failed = operations.where((operation) => operation.isFailed).length;
    _publish();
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
