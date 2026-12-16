import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/saga.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';
import 'package:sdcc_mobile/features/orders/presentation/order_detail_screen.dart';

import 'support/orders_fakes.dart';

void main() {
  FakeOrderRepository createOrders({List<Order> initial = const []}) {
    final repository = FakeOrderRepository(orders: initial);
    addTearDown(repository.dispose);
    return repository;
  }

  FakeSagaRepository createSagas({Map<String, SagaState> initial = const {}}) {
    final repository = FakeSagaRepository(initial: initial);
    addTearDown(repository.dispose);
    return repository;
  }

  FakeConnectivityService createConnectivity({
    ConnectionStatus status = ConnectionStatus.online,
  }) {
    final service = FakeConnectivityService(status: status);
    addTearDown(service.dispose);
    return service;
  }

  Future<void> pumpDetail(
    WidgetTester tester, {
    FakeOrderRepository? orders,
    FakeSagaRepository? sagas,
    FakeConnectivityService? connectivity,
    String orderNumber = 'ORD-101',
  }) async {
    await tester.pumpWidget(
      buildOrdersApp(
        dependencies: fakeOrdersDependencies(
          orders: orders,
          sagas: sagas,
          connectivity: connectivity,
        ),
        home: OrderDetailScreen(orderNumber: orderNumber),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'muestra el pedido y la línea de tiempo de la Saga sin conexión',
    (tester) async {
      final orders = createOrders(initial: [sampleOrder]);
      final sagas = createSagas(initial: {'ORD-101': sagaStateFor(sampleSaga)});
      final connectivity = createConnectivity(
        status: ConnectionStatus.offlineDevice,
      );

      await pumpDetail(
        tester,
        orders: orders,
        sagas: sagas,
        connectivity: connectivity,
      );

      expect(find.text('Laptop Pro 16'), findsOneWidget);
      expect(find.text('1 × \$ 99.98'), findsOneWidget);
      expect(find.text('Paso: PAYMENT'), findsOneWidget);
      expect(find.text('Correlación: corr-101'), findsOneWidget);
      // Chip de estado y hito completado de la línea de tiempo.
      expect(find.text('Pago autorizado'), findsNWidgets(2));
      expect(find.text('Preparación del pedido'), findsOneWidget);
      expect(find.text('Pedido completado'), findsOneWidget);
      expect(find.text('Saga actualizada: 02/01/2026 10:35'), findsOneWidget);
      expect(find.text('Mostrando datos guardados'), findsOneWidget);
      expect(find.byKey(const Key('offline_banner')), findsOneWidget);
    },
  );

  testWidgets('marca el origen remoto cuando la Saga viene del servidor', (
    tester,
  ) async {
    final sagas = createSagas(
      initial: {'ORD-101': sagaStateFor(sampleSaga, source: DataSource.remote)},
    );

    await pumpDetail(tester, sagas: sagas);

    expect(find.text('Actualizado desde el servidor'), findsOneWidget);
  });

  testWidgets('muestra el fallo de la Saga compensada', (tester) async {
    final failedSaga = Saga(
      orderNumber: 'ORD-101',
      status: 'COMPENSATING',
      currentStep: 'RELEASE_INVENTORY',
      failureReason: 'Stock agotado',
      updatedAt: DateTime(2026, 1, 2, 11),
    );
    final sagas = createSagas(initial: {'ORD-101': sagaStateFor(failedSaga)});

    await pumpDetail(tester, sagas: sagas);

    expect(find.text('Compensando'), findsOneWidget);
    expect(find.text('Compensando la Saga'), findsOneWidget);
    expect(find.byKey(const Key('saga_failure_state')), findsOneWidget);
    expect(find.text('Stock agotado'), findsOneWidget);
  });

  testWidgets('una Saga terminal muestra su insignia', (tester) async {
    final completedSaga = Saga(
      orderNumber: 'ORD-101',
      status: 'COMPLETED',
      terminal: true,
      updatedAt: DateTime(2026, 1, 2, 12),
    );
    final sagas = createSagas(
      initial: {'ORD-101': sagaStateFor(completedSaga)},
    );

    await pumpDetail(tester, sagas: sagas);

    expect(find.text('Completada'), findsOneWidget);
    expect(find.text('Estado terminal'), findsOneWidget);
  });

  testWidgets('sin Saga guardada ofrece reintentar y se resuscribe', (
    tester,
  ) async {
    final sagas = createSagas();

    await pumpDetail(tester, sagas: sagas);

    expect(find.byKey(const Key('saga_empty_state')), findsOneWidget);
    expect(sagas.watchCalls, 1);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(sagas.watchCalls, 2);
  });

  testWidgets('un error de la Saga muestra mensaje y reintento', (
    tester,
  ) async {
    final sagas = createSagas();

    await pumpDetail(tester, sagas: sagas);
    sagas.emitError('ORD-101', StateError('base caída'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('saga_error_state')), findsOneWidget);
    expect(find.text('No se pudo cargar la Saga'), findsOneWidget);

    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(sagas.watchCalls, 2);
  });

  testWidgets('el botón de refresco actualiza pedido y Saga', (tester) async {
    final orders = createOrders(initial: [sampleOrder]);
    final sagas = createSagas(initial: {'ORD-101': sagaStateFor(sampleSaga)});

    await pumpDetail(tester, orders: orders, sagas: sagas);

    await tester.tap(find.byKey(const Key('order_detail_refresh_button')));
    await tester.pumpAndSettle();

    expect(orders.refreshCalls, 1);
    expect(sagas.refreshed, ['ORD-101']);
  });

  testWidgets('sin pedido en caché la Saga se sigue mostrando', (tester) async {
    final orders = createOrders();
    final sagas = createSagas(initial: {'ORD-101': sagaStateFor(sampleSaga)});

    await pumpDetail(tester, orders: orders, sagas: sagas);

    expect(find.byKey(const Key('order_detail_missing_state')), findsOneWidget);
    expect(find.text('Preparación del pedido'), findsOneWidget);
  });
}
