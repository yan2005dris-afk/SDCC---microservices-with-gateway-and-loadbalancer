import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/connectivity/connectivity_service.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/create_order_handler.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/order_repository_impl.dart';
import 'package:sdcc_mobile/data/sync/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/local/dao_test_utils.dart';

/// Recorrido completo con piezas reales (SQLite, repositorio, conectividad y
/// motor de sincronización); solo la red y el backend son dobles.
///
/// Reproduce el fallo de la demo P06 → P07: compra sin red, la red vuelve
/// pero el primer probe falla, y aun así la app termina `online` y el pedido
/// se confirma una sola vez.

class _Network implements DeviceNetworkSource {
  bool up = false;
  final _changes = StreamController<bool>.broadcast();

  @override
  Future<bool> hasNetwork() async => up;

  @override
  Stream<bool> get onNetworkChanged => _changes.stream;

  void set(bool value) {
    up = value;
    _changes.add(value);
  }

  Future<void> dispose() => _changes.close();
}

/// Backend falso: idempotente por clave, como el `order-service` real.
class _Backend implements OrderApi {
  final Map<String, Order> created = {};
  int calls = 0;
  final List<Exception> failures = [];

  @override
  Future<List<Order>> fetchOrders() async => created.values.toList();

  @override
  Future<Order> createOrder(
    CreateOrderCommand command, {
    required String idempotencyKey,
  }) async {
    calls++;
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return created.putIfAbsent(
      idempotencyKey,
      () => Order(
        id: created.length + 1,
        orderNumber: 'ORD-${created.length + 1}',
        customerName: 'Demo',
        status: 'CONFIRMED',
        totalAmount: 10,
      ),
    );
  }
}

class _RecordingLogger implements AppLogger {
  final List<String> events = [];

  @override
  void log(
    String event, {
    LogLevel level = LogLevel.info,
    Map<String, Object?> fields = const {},
  }) => events.add(event);
}

/// Espera real (hay timers de reintento) hasta que se cumpla [condition].
Future<void> eventually(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('La condición no se cumplió a tiempo.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late PendingOperationDao pending;
  late _Network network;
  late _Backend backend;
  late _RecordingLogger logger;
  late DefaultConnectivityService connectivity;
  late OrderRepositoryImpl orders;
  late SyncService sync;
  late int probes;
  late bool backendUp;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    final db = await appDatabase.database;
    pending = PendingOperationDao(db, changes: changes);
    network = _Network();
    backend = _Backend();
    logger = _RecordingLogger();
    probes = 0;
    backendUp = false;
    connectivity = DefaultConnectivityService(
      networkSource: network,
      backendProbe: () async {
        probes++;
        return backendUp;
      },
      initialStatus: ConnectionStatus.offlineDevice,
      retryDelay: (_) => const Duration(milliseconds: 10),
      logger: logger,
    );
    orders = OrderRepositoryImpl(
      orders: OrderDao(db, changes: changes),
      syncMetadata: SyncMetadataDao(db, changes: changes),
      pendingOperations: pending,
      remoteApi: backend,
      connectivityService: connectivity,
    );
    sync = SyncService(
      pendingOperations: pending,
      connectivity: connectivity,
      handlers: [CreateOrderHandler(backend)],
      delay: (_) => Future<void>.delayed(const Duration(milliseconds: 5)),
      logger: logger,
    );
    sync.start();
  });

  tearDown(() async {
    await sync.dispose();
    await connectivity.dispose();
    await network.dispose();
    await changes.dispose();
    await appDatabase.close();
  });

  test(
    'compra sin red → reconexión con primer probe fallido → confirmado',
    () async {
      final result = await orders.createOrder(
        productCode: 'SKU-1',
        quantity: 2,
        checkoutId: 'checkout-1',
      );
      expect(result, isA<OrderPending>());
      expect(await pending.count(), 1);
      expect(backend.calls, 0);

      // La red vuelve antes que el backend: el primer probe falla.
      network.set(true);
      await eventually(() => probes >= 1);
      expect(connectivity.current, ConnectionStatus.backendUnavailable);

      // El backend se recupera: el reintento del probe lo detecta solo.
      backendUp = true;
      await eventually(() => connectivity.current == ConnectionStatus.online);

      // La reconexión dispara el flush y la cola se vacía.
      await eventually(
        () => sync.currentStatus.pending == 0 && !sync.currentStatus.syncing,
      );
      expect(backend.created, hasLength(1));
      expect(await pending.count(), 0);
      expect(
        logger.events,
        containsAllInOrder(['connectivity.changed', 'sync.sent', 'sync.flush']),
      );
    },
  );

  test(
    'un 5xx al reconectar se reintenta con la misma clave sin duplicar',
    () async {
      await orders.createOrder(productCode: 'SKU-1', quantity: 1);
      backend.failures.add(const ServerException());
      backendUp = true;

      network.set(true);

      await eventually(() => backend.created.length == 1);
      await eventually(() => sync.currentStatus.pending == 0);
      expect(backend.calls, 2);
      expect(backend.created, hasLength(1));
      expect(logger.events, contains('sync.retry'));
    },
  );

  test(
    'un rechazo definitivo queda visible y no bloquea al siguiente',
    () async {
      await orders.createOrder(productCode: 'SKU-AGOTADO', quantity: 99);
      await orders.createOrder(productCode: 'SKU-1', quantity: 1);
      backend.failures.add(
        const RejectedException('Stock insuficiente', statusCode: 409),
      );
      backendUp = true;

      network.set(true);

      await eventually(() => backend.created.length == 1);
      await eventually(() => sync.currentStatus.failed == 1);
      final queue = await pending.listPending();
      expect(queue, hasLength(1));
      expect(queue.single.isFailed, isTrue);
      expect(queue.single.lastError, 'Stock insuficiente');
    },
  );
}
