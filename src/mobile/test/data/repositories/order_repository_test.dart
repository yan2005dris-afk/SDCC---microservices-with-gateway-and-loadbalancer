import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/order_item.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/order_repository_impl.dart';
import 'package:sdcc_mobile/data/repositories/pending_operation_types.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/dao_test_utils.dart';

/// Remoto falso de pedidos: controla respuestas y fallos sin red.
class _FakeOrderApi implements OrderApi {
  List<Order> orders = const [];
  Object? fetchError;
  Completer<void>? fetchGate;
  Object? createError;
  Order? createdOrder;
  int createCalls = 0;
  String? lastIdempotencyKey;
  CreateOrderCommand? lastCommand;

  @override
  Future<List<Order>> fetchOrders() async {
    final gate = fetchGate;
    if (gate != null) await gate.future;
    final failure = fetchError;
    if (failure != null) throw failure;
    return orders;
  }

  @override
  Future<Order> createOrder(
    CreateOrderCommand command, {
    required String idempotencyKey,
  }) async {
    createCalls++;
    lastCommand = command;
    lastIdempotencyKey = idempotencyKey;
    final failure = createError;
    if (failure != null) throw failure;
    return createdOrder!;
  }
}

/// Conectividad falsa para probar el atajo sin red.
class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity(this.current);

  @override
  ConnectionStatus current;

  @override
  Stream<ConnectionStatus> get changes => const Stream.empty();

  @override
  Future<ConnectionStatus> checkNow() async => current;
}

void main() {
  setUpAll(sqfliteFfiInit);

  const firstOrder = Order(
    id: 101,
    orderNumber: 'ORD-101',
    customerName: 'Juan Perez',
    status: 'CONFIRMED',
    totalAmount: 99.98,
  );
  const secondOrder = Order(
    id: 102,
    orderNumber: 'ORD-102',
    customerName: 'Ana Gomez',
    status: 'CONFIRMED',
    totalAmount: 49.99,
  );
  final createdOrder = Order(
    id: 201,
    orderNumber: 'ORD-201',
    customerName: 'Juan Perez',
    status: 'CONFIRMED',
    totalAmount: 1899.99,
    createdAt: DateTime.utc(2026, 1, 2),
    items: const [
      OrderItem(
        id: 1,
        orderId: 201,
        productCode: 'PROD-001',
        productName: 'Laptop Pro 16',
        quantity: 1,
        unitPrice: 1899.99,
        subtotal: 1899.99,
      ),
    ],
  );
  final syncedAt = DateTime.utc(2026, 1, 2, 3, 4, 5);

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late OrderDao orderDao;
  late SyncMetadataDao syncMetadataDao;
  late PendingOperationDao pendingOperationDao;
  late _FakeOrderApi remote;
  late OrderRepositoryImpl repository;
  StreamCollector<OrdersState>? collector;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    orderDao = OrderDao(await appDatabase.database, changes: changes);
    syncMetadataDao = SyncMetadataDao(
      await appDatabase.database,
      changes: changes,
    );
    pendingOperationDao = PendingOperationDao(
      await appDatabase.database,
      changes: changes,
    );
    remote = _FakeOrderApi();
    repository = OrderRepositoryImpl(
      orders: orderDao,
      syncMetadata: syncMetadataDao,
      pendingOperations: pendingOperationDao,
      remoteApi: remote,
      idempotencyKeyGenerator: () => 'key-fija-1',
      remoteTimeout: const Duration(milliseconds: 100),
    );
  });

  tearDown(() async {
    await collector?.cancel();
    collector = null;
    await repository.dispose();
    await changes.dispose();
    await appDatabase.close();
  });

  test('emite primero la caché de pedidos con su fecha', () async {
    await orderDao.upsert(firstOrder);
    await syncMetadataDao.setLastUpdatedAt(SyncResource.orders, syncedAt);
    remote
      ..fetchGate = Completer<void>()
      ..orders = [firstOrder, secondOrder];

    collector = StreamCollector(repository.watchOrdersState());
    await waitUntil(() => collector!.values.isNotEmpty);

    final first = collector!.values.first;
    expect(first.items.map((o) => o.id), [101]);
    expect(first.source, DataSource.cache);
    expect(first.lastUpdatedAt, syncedAt);
  });

  test(
    'si el Gateway responde reemplaza la caché y marca source remote',
    () async {
      await orderDao.upsert(firstOrder);
      remote.orders = [secondOrder];

      collector = StreamCollector(repository.watchOrdersState());
      await waitUntil(
        () => collector!.values.any((s) => s.source == DataSource.remote),
      );

      expect((await orderDao.getAll()).single.id, 102);
      expect(collector!.values.last.source, DataSource.remote);
    },
  );

  test('si el Gateway falla conserva la caché de pedidos', () async {
    await orderDao.upsert(firstOrder);
    remote.fetchError = const NetworkException();

    collector = StreamCollector(repository.watchOrdersState());
    await waitUntil(() => collector!.values.isNotEmpty);
    await repository.refresh();
    await pumpEventQueue();

    expect(collector!.values.last.items.single.id, 101);
    expect(collector!.values.last.source, DataSource.cache);
  });

  test('watchOrders emite solo la lista de pedidos', () async {
    await orderDao.upsert(firstOrder);
    final orders = StreamCollector(repository.watchOrders());
    await waitUntil(() => orders.values.isNotEmpty);

    expect(orders.values.last.single.id, 101);
    await orders.cancel();
  });

  group('createOrder', () {
    test('201 confirmado: devuelve el pedido y lo guarda localmente', () async {
      remote.createdOrder = createdOrder;

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 1,
      );

      expect(result, isA<OrderConfirmed>());
      final confirmed = result as OrderConfirmed;
      expect(confirmed.order.id, 201);
      expect((await orderDao.findById(201))?.orderNumber, 'ORD-201');
      expect(remote.lastIdempotencyKey, 'key-fija-1');
      expect(remote.lastCommand?.toJson(), {
        'productCode': 'PROD-001',
        'quantity': 1,
      });
      expect(await pendingOperationDao.count(), 0);
    });

    test('400: rechazo definitivo con el mensaje del servidor', () async {
      remote.createError = const RejectedException(
        'Stock insuficiente',
        statusCode: 400,
      );

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 99,
      );

      expect(result, isA<OrderRejected>());
      expect((result as OrderRejected).message, 'Stock insuficiente');
      expect(await pendingOperationDao.count(), 0);
    });

    test('422: rechazo definitivo con el mensaje del servidor', () async {
      remote.createError = const RejectedException(
        'Producto no existe en inventario',
        statusCode: 422,
      );

      final result = await repository.createOrder(
        productCode: 'NO-EXISTE',
        quantity: 1,
      );

      expect(result, isA<OrderRejected>());
      expect(
        (result as OrderRejected).message,
        'Producto no existe en inventario',
      );
      expect(await pendingOperationDao.count(), 0);
    });

    test('timeout o error de red: queda pendiente, nunca confirmado', () async {
      remote.createError = const NetworkException();

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 2,
      );

      expect(result, isA<OrderPending>());
      final pending = result as OrderPending;
      expect(pending.operation.id, isNotNull);
      expect(pending.operation.type, PendingOperationType.createOrder);
      expect(pending.operation.idempotencyKey, remote.lastIdempotencyKey);
      expect(pending.operation.idempotencyKey, 'key-fija-1');
      expect(jsonDecode(pending.operation.payload), {
        'productCode': 'PROD-001',
        'quantity': 2,
      });
      expect(pending.operation.lastError, isNotNull);

      final stored = await pendingOperationDao.listPending();
      expect(stored.single.id, pending.operation.id);
      expect(stored.single.idempotencyKey, 'key-fija-1');
    });

    test(
      '5xx: se trata como pendiente (el resultado remoto es desconocido)',
      () async {
        remote.createError = const ServerException(statusCode: 503);

        final result = await repository.createOrder(
          productCode: 'PROD-001',
          quantity: 1,
        );

        expect(result, isA<OrderPending>());
        expect(await pendingOperationDao.count(), 1);
      },
    );

    test('408: el Gateway pide reintento y se encola como pendiente',
        () async {
      remote.createError = const RejectedException(
        'El servidor tardó demasiado.',
        statusCode: 408,
      );

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 1,
      );

      expect(result, isA<OrderPending>());
      expect(await pendingOperationDao.count(), 1);
    });

    test('429: límite de peticiones se encola en vez de rechazarse',
        () async {
      remote.createError = const RejectedException(
        'Demasiadas peticiones.',
        statusCode: 429,
      );

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 1,
      );

      expect(result, isA<OrderPending>());
      expect(await pendingOperationDao.count(), 1);
    });

    test('401: rechazo definitivo con el mensaje de sesión y sin encolar',
        () async {
      remote.createError = const UnauthorizedException();

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 1,
      );

      expect(result, isA<OrderRejected>());
      expect((result as OrderRejected).message, contains('sesión'));
      expect(await pendingOperationDao.count(), 0);
    });

    test('timeout del Gateway: se encola, nunca se reporta éxito', () async {
      remote.createError = TimeoutException('sin respuesta');

      final result = await repository.createOrder(
        productCode: 'PROD-001',
        quantity: 1,
      );

      expect(result, isA<OrderPending>());
      expect(await pendingOperationDao.count(), 1);
    });

    test('sin generador inyectado usa claves de idempotencia únicas',
        () async {
      await repository.dispose();
      repository = OrderRepositoryImpl(
        orders: orderDao,
        syncMetadata: syncMetadataDao,
        pendingOperations: pendingOperationDao,
        remoteApi: remote,
      );
      remote.createError = const NetworkException();

      await repository.createOrder(productCode: 'PROD-001', quantity: 1);
      await repository.createOrder(productCode: 'PROD-001', quantity: 1);

      final stored = await pendingOperationDao.listPending();
      expect(stored, hasLength(2));
      expect(stored.map((operation) => operation.idempotencyKey).toSet(),
          hasLength(2));
    });

    test('sin red: encola sin llamar al remoto', () async {
      await repository.dispose();
      repository = OrderRepositoryImpl(
        orders: orderDao,
        syncMetadata: syncMetadataDao,
        pendingOperations: pendingOperationDao,
        remoteApi: remote,
        connectivityService: _FakeConnectivity(ConnectionStatus.offlineDevice),
        idempotencyKeyGenerator: () => 'key-offline',
      );

      final result = await repository.createOrder(
        productCode: 'PROD-002',
        quantity: 3,
      );

      expect(result, isA<OrderPending>());
      expect((result as OrderPending).operation.idempotencyKey, 'key-offline');
      expect(remote.createCalls, 0);
      expect(await pendingOperationDao.count(), 1);
    });

    test(
      'la enésima llamada reutiliza la clave si ya existía en la cola',
      () async {
        remote.createError = const NetworkException();
        await repository.createOrder(productCode: 'PROD-001', quantity: 1);
        await repository.createOrder(productCode: 'PROD-001', quantity: 1);

        // El generador fijo produce la misma clave: la cola es idempotente.
        expect(await pendingOperationDao.count(), 1);
      },
    );
  });
}
