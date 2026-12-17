import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/order_item.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/models/saga.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';
import 'package:sdcc_mobile/features/orders/application/orders_dependencies.dart';
import 'package:sdcc_mobile/features/orders/presentation/orders_screen.dart';

/// Repositorio de pedidos falso: emite el historial actual y luego lo que
/// controlen los tests, sin red ni SQLite.
class FakeOrderRepository implements OrderRepository {
  FakeOrderRepository({List<Order> orders = const []}) : _current = orders;

  List<Order> _current;
  final _controller = StreamController<List<Order>>.broadcast(sync: true);

  /// Si no es `null`, [watchOrders] falla al suscribirse.
  Object? watchError;

  int watchCalls = 0;
  int refreshCalls = 0;

  @override
  Stream<List<Order>> watchOrders() async* {
    watchCalls++;
    final failure = watchError;
    if (failure != null) throw failure;
    yield _current;
    yield* _controller.stream;
  }

  @override
  Future<CreateOrderResult> createOrder({
    required String productCode,
    required int quantity,
    String? checkoutId,
  }) async => throw UnimplementedError('No se usa en pruebas de lectura');

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }

  /// Publica un historial nuevo a los suscriptores activos.
  void emit(List<Order> orders) {
    _current = orders;
    _controller.add(orders);
  }

  void emitError(Object error) => _controller.addError(error);

  Future<void> dispose() => _controller.close();
}

/// Repositorio de Sagas falso por número de pedido.
class FakeSagaRepository implements SagaRepository {
  FakeSagaRepository({Map<String, SagaState> initial = const {}}) {
    _current.addAll(initial);
  }

  final Map<String, SagaState> _current = {};
  final Map<String, StreamController<SagaState>> _controllers = {};

  int watchCalls = 0;
  final List<String> refreshed = [];

  StreamController<SagaState> _controllerFor(String orderNumber) =>
      _controllers.putIfAbsent(
        orderNumber,
        () => StreamController<SagaState>.broadcast(sync: true),
      );

  @override
  Stream<SagaState> watchSaga(String orderNumber) async* {
    watchCalls++;
    yield _current[orderNumber] ?? const SagaState();
    yield* _controllerFor(orderNumber).stream;
  }

  @override
  Future<void> refresh(String orderNumber) async {
    refreshed.add(orderNumber);
  }

  /// Publica un estado nuevo para [orderNumber].
  void emit(String orderNumber, SagaState state) {
    _current[orderNumber] = state;
    _controllerFor(orderNumber).add(state);
  }

  void emitError(String orderNumber, Object error) =>
      _controllerFor(orderNumber).addError(error);

  Future<void> dispose() async {
    for (final controller in _controllers.values) {
      await controller.close();
    }
  }
}

/// Conectividad falsa: el estado lo fijan los tests.
class FakeConnectivityService implements ConnectivityService {
  FakeConnectivityService({ConnectionStatus status = ConnectionStatus.online})
    : _current = status;

  ConnectionStatus _current;
  final _controller = StreamController<ConnectionStatus>.broadcast(sync: true);

  int checkNowCalls = 0;

  @override
  ConnectionStatus get current => _current;

  @override
  Stream<ConnectionStatus> get changes => _controller.stream;

  @override
  Future<ConnectionStatus> checkNow() async {
    checkNowCalls++;
    return _current;
  }

  void emit(ConnectionStatus status) {
    _current = status;
    _controller.add(status);
  }

  Future<void> dispose() => _controller.close();
}

/// Crea dependencias falsas con lo que no se indique por defecto.
OrdersDependencies fakeOrdersDependencies({
  OrderRepository? orders,
  SagaRepository? sagas,
  ConnectivityService? connectivity,
  Stream<DateTime?>? ordersLastUpdated,
  Stream<List<PendingOperation>>? pendingOperations,
}) => OrdersDependencies(
  orders: orders ?? FakeOrderRepository(),
  sagas: sagas ?? FakeSagaRepository(),
  connectivity: connectivity ?? FakeConnectivityService(),
  ordersLastUpdated:
      ordersLastUpdated ?? Stream.value(DateTime(2026, 1, 2, 3, 4)),
  pendingOperations: pendingOperations,
);

/// App mínima con las dependencias de pedidos sustituidas.
Widget buildOrdersApp({
  required OrdersDependencies dependencies,
  Widget? home,
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: [
    ordersDependenciesProvider.overrideWithValue(AsyncValue.data(dependencies)),
    ...overrides,
  ],
  child: MaterialApp(theme: AppTheme.light, home: home ?? const OrdersScreen()),
);

/// Pedido de ejemplo con una línea.
final sampleOrder = Order(
  id: 101,
  orderNumber: 'ORD-101',
  customerName: 'Juan Perez',
  status: 'CONFIRMED',
  totalAmount: 99.98,
  createdAt: DateTime(2026, 1, 2, 10, 30),
  items: const [
    OrderItem(
      id: 1,
      orderId: 101,
      productCode: 'PROD-001',
      productName: 'Laptop Pro 16',
      quantity: 1,
      unitPrice: 99.98,
      subtotal: 99.98,
    ),
  ],
);

/// Saga de ejemplo en un estado intermedio del camino feliz.
final sampleSaga = Saga(
  orderNumber: 'ORD-101',
  status: 'PAYMENT_AUTHORIZED',
  currentStep: 'PAYMENT',
  correlationId: 'corr-101',
  updatedAt: DateTime(2026, 1, 2, 10, 35),
);

/// Estado de UI de una Saga con su línea de tiempo derivada.
SagaState sagaStateFor(Saga saga, {DataSource source = DataSource.cache}) =>
    SagaState(
      saga: saga,
      source: source,
      lastUpdatedAt: saga.updatedAt,
      timeline: SagaTimeline.from(saga),
    );
