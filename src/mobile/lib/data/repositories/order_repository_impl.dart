import 'dart:async';
import 'dart:convert';

import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/offline_first_watcher.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/pending_operation_types.dart';
import 'package:sdcc_mobile/data/repositories/refresh_guard.dart';
import 'package:uuid/uuid.dart';

/// Repositorio de pedidos offline-first (W3 lectura + W4 escritura).
///
/// Lectura: caché primero y refresco del Gateway en segundo plano, igual que
/// el catálogo. Escritura: con red se intenta el `POST`; si el servidor
/// rechaza (4xx) se informa el rechazo, y si no se pudo saber el resultado
/// (timeout, error de red o 5xx) se encola con la misma `Idempotency-Key`.
class OrderRepositoryImpl implements OrderRepository {
  OrderRepositoryImpl({
    required OrderDao orders,
    required SyncMetadataDao syncMetadata,
    required PendingOperationDao pendingOperations,
    required OrderApi remoteApi,
    ConnectivityService? connectivityService,
    String Function()? idempotencyKeyGenerator,
    this.remoteTimeout = const Duration(seconds: 5),
  }) : _orderDao = orders,
       _syncMetadataDao = syncMetadata,
       _pendingOperationDao = pendingOperations,
       _remote = remoteApi,
       _connectivity = connectivityService,
       _newIdempotencyKey =
           idempotencyKeyGenerator ?? (() => const Uuid().v4());

  final OrderDao _orderDao;
  final SyncMetadataDao _syncMetadataDao;
  final PendingOperationDao _pendingOperationDao;
  final OrderApi _remote;

  /// Fuente de conectividad; si es `null` se intenta el remoto siempre.
  final ConnectivityService? _connectivity;

  /// Generador de claves de idempotencia (inyectable en tests).
  final String Function() _newIdempotencyKey;

  /// Tiempo máximo que se espera al Gateway en las lecturas.
  final Duration remoteTimeout;

  final RefreshGuard _refreshGuard = RefreshGuard();
  final StreamController<DataSource> _sourceController =
      StreamController<DataSource>.broadcast(sync: true);
  DataSource _source = DataSource.cache;

  @override
  Stream<List<Order>> watchOrders() =>
      watchOrdersState().map((state) => state.items);

  /// Igual que [watchOrders] pero conservando origen y fecha de actualización.
  Stream<OrdersState> watchOrdersState() => OfflineFirstWatcher<OrdersState>(
    notifier: _orderDao.changes,
    watchedTables: {
      OrderDao.ordersTable,
      OrderDao.itemsTable,
      SyncMetadataDao.table,
    },
    sourceStream: _sourceController.stream,
    reader: _readState,
    onStart: _refreshQuietly,
  ).watch();

  Future<OrdersState> _readState() async => OrdersState(
    items: await _orderDao.getAll(),
    source: _source,
    lastUpdatedAt: await _syncMetadataDao.lastUpdatedAt(SyncResource.orders),
  );

  @override
  Future<void> refresh() => _refreshQuietly();

  @override
  Future<CreateOrderResult> createOrder({
    required String productCode,
    required int quantity,
    String? checkoutId,
  }) async {
    final command = CreateOrderCommand(
      productCode: productCode,
      quantity: quantity,
    );
    // La clave se genera una vez y se conserva durante todo el intento: si se
    // encola, el reintento reutiliza exactamente la misma.
    final idempotencyKey = _newIdempotencyKey();

    final connectivity = _connectivity;
    if (connectivity != null &&
        connectivity.current == ConnectionStatus.offlineDevice) {
      return OrderPending(
        await _enqueue(command, idempotencyKey, checkoutId: checkoutId),
      );
    }

    try {
      final order = await _remote.createOrder(
        command,
        idempotencyKey: idempotencyKey,
      );
      await _orderDao.upsert(order);
      return OrderConfirmed(order);
    } on RejectedException catch (error) {
      // 408/429 son reintentables; el resto de 4xx es un rechazo definitivo.
      if (error.statusCode == 408 || error.statusCode == 429) {
        return OrderPending(
          await _enqueue(
            command,
            idempotencyKey,
            error: error.message,
            checkoutId: checkoutId,
          ),
        );
      }
      return OrderRejected(error.message);
    } on UnauthorizedException catch (error) {
      return OrderRejected(error.message);
    } on AppException catch (error) {
      // Timeout, red o 5xx: el resultado remoto es desconocido. Nunca éxito.
      return OrderPending(
        await _enqueue(
          command,
          idempotencyKey,
          error: error.message,
          checkoutId: checkoutId,
        ),
      );
    } on TimeoutException catch (error) {
      return OrderPending(
        await _enqueue(
          command,
          idempotencyKey,
          error: error.message,
          checkoutId: checkoutId,
        ),
      );
    }
  }

  Future<void> _refreshQuietly() async {
    final succeeded = await _refreshGuard.run(_refreshRemote);
    _setSource(succeeded ? DataSource.remote : DataSource.cache);
  }

  Future<void> _refreshRemote() async {
    final orders = await _remote.fetchOrders().timeout(remoteTimeout);
    await _orderDao.replaceAll(orders);
  }

  /// Guarda la operación en la cola local y la devuelve con su id.
  Future<PendingOperation> _enqueue(
    CreateOrderCommand command,
    String idempotencyKey, {
    String? error,
    String? checkoutId,
  }) async {
    final operation = PendingOperation(
      type: PendingOperationType.createOrder,
      // `checkoutId` es metadato local: SyncService arma el comando solo con
      // los campos del pedido, así que nunca llega al backend.
      payload: jsonEncode({
        ...command.toJson(),
        if (checkoutId != null) PendingOperationPayload.checkoutId: checkoutId,
      }),
      idempotencyKey: idempotencyKey,
      createdAt: DateTime.now().toUtc(),
      lastError: error,
    );
    final id = await _pendingOperationDao.enqueue(operation);
    return operation.copyWith(id: id);
  }

  void _setSource(DataSource value) {
    _source = value;
    if (!_sourceController.isClosed) {
      _sourceController.add(value);
    }
  }

  /// Libera el notificador de origen (tests; en la app vive con el proceso).
  Future<void> dispose() => _sourceController.close();
}
