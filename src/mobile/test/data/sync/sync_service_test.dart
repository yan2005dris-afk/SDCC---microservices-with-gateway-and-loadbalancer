import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/create_order_handler.dart';
import 'package:sdcc_mobile/data/repositories/pending_operation_types.dart';
import 'package:sdcc_mobile/data/sync/sync_service.dart';
import 'package:sdcc_mobile/data/sync/sync_status.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/dao_test_utils.dart';

/// API falsa que registra envíos y responde como el backend real:
/// crea un pedido por clave de idempotencia y devuelve el mismo en el replay.
class _FakeOrderApi implements OrderApi {
  final List<String> keys = [];
  final List<CreateOrderCommand> commands = [];
  final List<Exception> failures = [];
  final Map<String, Order> _ordersByKey = {};

  /// Si es true, el envío crea el pedido en el «servidor» pero la respuesta se
  /// pierde (error de red): el reintento debe recibir el pedido ya creado.
  bool loseNextResponse = false;

  /// Bloquea los envíos hasta completarse (para probar concurrencia).
  Completer<void>? block;

  int calls = 0;
  int _inFlight = 0;
  int maxInFlight = 0;
  int _nextId = 1;

  /// Pedidos realmente creados: el doble envío no debe aumentarlo.
  int get createdOrders => _ordersByKey.length;

  @override
  Future<List<Order>> fetchOrders() async => const [];

  @override
  Future<Order> createOrder(
    CreateOrderCommand command, {
    required String idempotencyKey,
  }) async {
    calls++;
    keys.add(idempotencyKey);
    commands.add(command);
    _inFlight++;
    if (_inFlight > maxInFlight) maxInFlight = _inFlight;
    try {
      await block?.future;
      if (failures.isNotEmpty) throw failures.removeAt(0);

      final existing = _ordersByKey[idempotencyKey];
      if (existing != null) return existing; // replay idempotente (200)

      final order = Order(
        id: _nextId++,
        customerName: command.customerName ?? 'Demo',
        status: 'CONFIRMED',
        totalAmount: 10,
      );
      _ordersByKey[idempotencyKey] = order;
      if (loseNextResponse) {
        loseNextResponse = false;
        throw const NetworkException('Se perdió la respuesta del servidor.');
      }
      return order;
    } finally {
      _inFlight--;
    }
  }
}

/// Conectividad controlable: cada test decide qué estado emitir.
class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity({ConnectionStatus initial = ConnectionStatus.online})
    : _current = initial;

  ConnectionStatus _current;
  final _controller = StreamController<ConnectionStatus>.broadcast();
  int checks = 0;

  /// Si no es null, [checkNow] lanza este error (comprobación inicial rota).
  Object? checkError;

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _controller.stream;

  @override
  Future<ConnectionStatus> checkNow() async {
    checks++;
    final error = checkError;
    if (error != null) throw error;
    return _current;
  }

  void emit(ConnectionStatus status) {
    _current = status;
    _controller.add(status);
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late PendingOperationDao dao;
  late _FakeConnectivity connectivity;
  late _FakeOrderApi api;
  late List<Duration> waits;
  late SyncService service;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    dao = PendingOperationDao(await appDatabase.database, changes: changes);
    connectivity = _FakeConnectivity();
    api = _FakeOrderApi();
    waits = [];
    service = SyncService(
      pendingOperations: dao,
      connectivity: connectivity,
      handlers: [CreateOrderHandler(api)],
      // La pausa real entre reintentos se sustituye por un registro.
      delay: (duration) async => waits.add(duration),
    );
  });

  tearDown(() async {
    await service.dispose();
    await connectivity.dispose();
    await changes.dispose();
    await appDatabase.close();
  });

  PendingOperation operation({
    String key = 'key-1',
    DateTime? createdAt,
    String type = PendingOperationType.createOrder,
    String? payload,
  }) => PendingOperation(
    type: type,
    payload:
        payload ??
        jsonEncode({
          'productCode': 'SKU-1',
          'quantity': 2,
          'customerName': 'Ana',
        }),
    idempotencyKey: key,
    createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
  );

  test('el backoff por defecto crece 2, 4, 8… y se corta en 30 s', () {
    expect(
      [
        for (var attempt = 1; attempt <= 7; attempt++)
          defaultSyncBackoff(attempt),
      ],
      [
        for (final seconds in [2, 4, 8, 16, 30, 30, 30])
          Duration(seconds: seconds),
      ],
    );
  });

  test('doble envío con la misma Idempotency-Key = un solo pedido', () async {
    await dao.enqueue(operation(key: 'key-replay'));
    api.loseNextResponse = true;

    await service.syncNow();

    // Dos envíos, la misma clave y un único pedido creado en el servidor.
    expect(api.calls, 2);
    expect(api.keys, ['key-replay', 'key-replay']);
    expect(api.createdOrders, 1);
    expect(api.commands.first.productCode, 'SKU-1');
    expect(api.commands.first.quantity, 2);
    expect(api.commands.first.customerName, 'Ana');
    // La pendiente se elimina cuando el replay confirma que el pedido existe.
    expect(await dao.count(), 0);
    expect(waits, [const Duration(seconds: 2)]);
  });

  test('los fallos de red se reintentan con backoff 2, 4 y 8 s', () async {
    await dao.enqueue(operation(key: 'key-backoff'));
    api.failures.addAll([
      const NetworkException(),
      const NetworkException(),
      const NetworkException(),
    ]);

    await service.syncNow();

    expect(waits, [
      const Duration(seconds: 2),
      const Duration(seconds: 4),
      const Duration(seconds: 8),
    ]);
    expect(api.calls, 4);
    expect(api.keys.toSet(), {'key-backoff'});
    expect(await dao.count(), 0);
  });

  test('un timeout también se conserva y se reintenta', () async {
    await dao.enqueue(operation(key: 'key-timeout'));
    api.failures.add(TimeoutException('sin respuesta'));

    await service.syncNow();

    expect(waits, [const Duration(seconds: 2)]);
    expect(api.calls, 2);
    expect(await dao.count(), 0);
  });

  test('un 4xx definitivo se marca fallido y no se reintenta solo', () async {
    await dao.enqueue(operation(key: 'key-422'));
    api.failures.add(
      const RejectedException('Stock insuficiente para SKU-1', statusCode: 422),
    );

    await service.syncNow(retryFailed: false);
    // Un nuevo flush automático respeta el fallo definitivo.
    await service.syncNow(retryFailed: false);

    expect(api.calls, 1);
    expect(waits, isEmpty);
    final stored = (await dao.listPending()).single;
    expect(stored.lastError, 'Stock insuficiente para SKU-1');
    expect(stored.attempts, 1);
  });

  test('un 401 al enviar se marca fallido y no se reintenta', () async {
    await dao.enqueue(operation(key: 'key-401'));
    api.failures.add(const UnauthorizedException());

    await service.syncNow(retryFailed: false);

    expect(api.calls, 1);
    expect(waits, isEmpty);
    final stored = (await dao.listPending()).single;
    expect(stored.lastError, contains('sesión'));
  });

  test('un 429 se reintenta con backoff en vez de darse por rechazado',
      () async {
    await dao.enqueue(operation(key: 'key-429'));
    api.failures.add(
      const RejectedException('Demasiadas peticiones', statusCode: 429),
    );

    await service.syncNow();

    expect(waits, [const Duration(seconds: 2)]);
    expect(api.calls, 2);
    expect(await dao.count(), 0);
  });

  test('si se pierde la conexión durante el backoff conserva la operación',
      () async {
    await dao.enqueue(operation(key: 'key-lost'));
    api.failures.add(const NetworkException());

    final offlineService = SyncService(
      pendingOperations: dao,
      connectivity: connectivity,
      handlers: [CreateOrderHandler(api)],
      delay: (duration) async {
        waits.add(duration);
        connectivity.emit(ConnectionStatus.offlineDevice);
      },
    );
    addTearDown(offlineService.dispose);

    await offlineService.syncNow();

    expect(api.calls, 1);
    expect(waits, [const Duration(seconds: 2)]);
    expect(await dao.count(), 1);
  });

  test('un error de la comprobación inicial no rompe start()', () async {
    connectivity.emit(ConnectionStatus.offlineDevice);
    connectivity.checkError = StateError('sin plugin de conectividad');

    service.start();
    await pumpEventQueue();

    expect(service.currentStatus.syncing, isFalse);
  });

  test('un fallo inesperado del flush automático se publica sin romper',
      () async {
    final failingDao = _FailingPendingDao(await appDatabase.database);
    final autoService = SyncService(
      pendingOperations: failingDao,
      connectivity: connectivity,
      handlers: [CreateOrderHandler(api)],
    );
    addTearDown(autoService.dispose);

    autoService.start(); // online: lanza el flush automático
    await waitUntil(() => autoService.currentStatus.lastError != null);

    expect(autoService.currentStatus.lastError, contains('cola rota'));
    expect(autoService.currentStatus.syncing, isFalse);
  });

  test('el flush manual sí puede reintentar una operación rechazada', () async {
    await dao.enqueue(operation(key: 'key-422'));
    api.failures.add(const RejectedException('Stock insuficiente'));

    await service.syncNow(retryFailed: false);
    expect(api.calls, 1);
    expect(await dao.count(), 1);

    // El usuario pulsa «Sincronizar ahora»: se reintenta y esta vez funciona.
    await service.syncNow();
    expect(api.calls, 2);
    expect(await dao.count(), 0);
  });

  test('un solo flush a la vez aunque se pida dos veces', () async {
    await dao.enqueue(operation(key: 'key-concurrent'));
    api.block = Completer<void>();

    final first = service.syncNow();
    final second = service.syncNow();

    expect(identical(first, second), isTrue);
    await waitUntil(() => api.calls == 1);

    api.block!.complete();
    await first;

    expect(api.calls, 1);
    expect(api.maxInFlight, 1);
    expect(await dao.count(), 0);
  });

  test('al reconectar vacía la cola en FIFO una sola vez', () async {
    await dao.enqueue(
      operation(key: 'key-1', createdAt: DateTime.utc(2026, 1, 1)),
    );
    await dao.enqueue(
      operation(key: 'key-2', createdAt: DateTime.utc(2026, 1, 2)),
    );

    final statuses = <SyncStatus>[];
    final subscription = service.status.listen(statuses.add);
    service.start();
    // Ya estaba online: el flush automático arranca al iniciar.
    connectivity.emit(ConnectionStatus.online);
    connectivity.emit(ConnectionStatus.online);

    await waitUntil(() => api.calls == 2);
    await waitUntil(
      () =>
          statuses.isNotEmpty &&
          !statuses.last.syncing &&
          statuses.last.pending == 0,
    );

    expect(api.keys, ['key-1', 'key-2']);
    expect(api.calls, 2);
    await subscription.cancel();
  });

  test('sin conexión no se envía nada y la cola se conserva', () async {
    await dao.enqueue(operation(key: 'key-offline'));
    connectivity.emit(ConnectionStatus.offlineDevice);

    await service.syncNow();

    expect(api.calls, 0);
    expect(await dao.count(), 1);
  });

  test('expone el contador de pendientes y el estado del flush', () async {
    // Sin red al arrancar: no hay flush automático y el contador es estable.
    connectivity.emit(ConnectionStatus.offlineDevice);
    final statuses = <SyncStatus>[];
    final subscription = service.status.listen(statuses.add);
    service.start();
    await waitUntil(() => statuses.isNotEmpty);

    await dao.enqueue(operation(key: 'key-count'));
    await waitUntil(() => statuses.last.pending == 1);

    connectivity.emit(ConnectionStatus.online);
    await waitUntil(() => !statuses.last.syncing && statuses.last.pending == 0);
    expect(api.calls, 1);
    await subscription.cancel();
  });

  group('estado persistente de la cola (esquema v2)', () {
    test('un rechazo definitivo queda como failed y sobrevive al reinicio',
        () async {
      await dao.enqueue(operation(key: 'key-422'));
      api.failures.add(const RejectedException('Sin stock', statusCode: 422));

      await service.syncNow(retryFailed: false);

      final stored = (await dao.listPending()).single;
      expect(stored.status, PendingOperationStatus.failed);
      expect(stored.isFailed, isTrue);

      // Una instancia nueva (app reiniciada) no lo reintenta sola.
      final restarted = SyncService(
        pendingOperations: dao,
        connectivity: connectivity,
        handlers: [CreateOrderHandler(api)],
        delay: (duration) async => waits.add(duration),
      );
      addTearDown(restarted.dispose);
      await restarted.syncNow(retryFailed: false);

      expect(api.calls, 1);
      expect(restarted.currentStatus.failed, 1);
      expect(restarted.currentStatus.pending, 1);
    });

    test('un fallo transitorio guarda next_retry_at según el backoff',
        () async {
      final now = DateTime.utc(2026, 12, 17, 10);
      await dao.enqueue(operation(key: 'key-retry'));
      api.failures.add(const NetworkException());

      final clocked = SyncService(
        pendingOperations: dao,
        connectivity: connectivity,
        handlers: [CreateOrderHandler(api)],
        clock: () => now,
        // La conexión cae durante la espera: la operación queda programada.
        delay: (duration) async {
          waits.add(duration);
          connectivity.emit(ConnectionStatus.offlineDevice);
        },
      );
      addTearDown(clocked.dispose);

      await clocked.syncNow();

      final stored = (await dao.listPending()).single;
      expect(stored.status, PendingOperationStatus.pending);
      expect(stored.attempts, 1);
      expect(stored.nextRetryAt, now.add(const Duration(seconds: 2)));
    });

    test('al reiniciar espera el next_retry_at pendiente antes de reenviar',
        () async {
      final now = DateTime.utc(2026, 12, 17, 10);
      final id = await dao.enqueue(operation(key: 'key-scheduled'));
      await dao.markRetry(
        id,
        error: 'sin red',
        nextRetryAt: now.add(const Duration(seconds: 8)),
      );

      final clocked = SyncService(
        pendingOperations: dao,
        connectivity: connectivity,
        handlers: [CreateOrderHandler(api)],
        clock: () => now,
        delay: (duration) async => waits.add(duration),
      );
      addTearDown(clocked.dispose);

      await clocked.syncNow(retryFailed: false);

      expect(waits, [const Duration(seconds: 8)]);
      expect(api.calls, 1);
      expect(await dao.count(), 0);
    });

    test('el backoff sigue los intentos acumulados de la operación', () async {
      final id = await dao.enqueue(operation(key: 'key-history'));
      // Dos fallos en una ejecución anterior de la app.
      for (var i = 0; i < 2; i++) {
        await dao.markRetry(
          id,
          error: 'sin red',
          nextRetryAt: DateTime.utc(2000),
        );
      }
      api.failures.add(const NetworkException());

      await service.syncNow();

      // Tercer intento acumulado → 8 s, no 2 s.
      expect(waits, [const Duration(seconds: 8)]);
      expect(await dao.count(), 0);
    });

    test('un tipo sin manejador registrado se rechaza sin llamar a la API',
        () async {
      final bare = SyncService(
        pendingOperations: dao,
        connectivity: connectivity,
        handlers: const [],
        delay: (duration) async => waits.add(duration),
      );
      addTearDown(bare.dispose);
      await dao.enqueue(operation(key: 'key-orphan'));

      await bare.syncNow();

      expect(api.calls, 0);
      final stored = (await dao.listPending()).single;
      expect(stored.isFailed, isTrue);
      expect(stored.lastError, contains(PendingOperationType.createOrder));
    });
  });

  test(
    'una operación desconocida o inválida se marca fallida sin API',
    () async {
      await dao.enqueue(operation(key: 'key-unknown', type: 'OTHER'));
      await dao.enqueue(operation(key: 'key-bad', payload: 'no-json'));

      await service.syncNow();

      expect(api.calls, 0);
      final stored = await dao.listPending();
      expect(stored, hasLength(2));
      expect(
        stored.every((op) => op.attempts == 1 && op.lastError != null),
        isTrue,
      );
    },
  );
}

/// DAO cuya consulta de la cola falla: simula un fallo inesperado del flush.
class _FailingPendingDao extends PendingOperationDao {
  _FailingPendingDao(super.database);

  @override
  Stream<List<PendingOperation>> watchPending() => const Stream.empty();

  @override
  Future<List<PendingOperation>> listPending() async =>
      throw StateError('cola rota');
}
