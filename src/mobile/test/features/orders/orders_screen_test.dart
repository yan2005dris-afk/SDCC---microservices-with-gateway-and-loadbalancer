import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';
import 'package:sdcc_mobile/features/orders/application/pending_order_actions.dart';
import 'package:sdcc_mobile/features/orders/presentation/orders_screen.dart';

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

  testWidgets('muestra el historial guardado y su fecha sin conexión', (
    tester,
  ) async {
    final orders = createOrders(initial: [sampleOrder]);
    final sagas = createSagas();
    final connectivity = createConnectivity(
      status: ConnectionStatus.offlineDevice,
    );

    await tester.pumpWidget(
      buildOrdersApp(
        dependencies: fakeOrdersDependencies(
          orders: orders,
          sagas: sagas,
          connectivity: connectivity,
          ordersLastUpdated: Stream.value(DateTime(2026, 1, 2, 3, 4)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ORD-101'), findsOneWidget);
    expect(find.text('Confirmado'), findsOneWidget);
    expect(find.text('1 artículo'), findsOneWidget);
    expect(find.text('\$ 99.98'), findsOneWidget);
    expect(find.text('02/01/2026 10:30'), findsOneWidget);
    expect(find.byKey(const Key('offline_banner')), findsOneWidget);
    expect(
      find.text('Sin conexión: se muestran los datos guardados.'),
      findsOneWidget,
    );
    expect(find.text('Última actualización: 02/01/2026 03:04'), findsOneWidget);
  });

  testWidgets('distingue el backend caído de la falta de red', (tester) async {
    final connectivity = createConnectivity(
      status: ConnectionStatus.backendUnavailable,
    );

    await tester.pumpWidget(
      buildOrdersApp(
        dependencies: fakeOrdersDependencies(connectivity: connectivity),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('Servidor no disponible: se muestran los datos guardados.'),
      findsOneWidget,
    );
  });

  testWidgets('no muestra banner cuando hay conexión completa', (tester) async {
    await tester.pumpWidget(
      buildOrdersApp(dependencies: fakeOrdersDependencies()),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('offline_banner')), findsNothing);
  });

  testWidgets('muestra el estado vacío cuando no hay pedidos', (tester) async {
    await tester.pumpWidget(
      buildOrdersApp(dependencies: fakeOrdersDependencies()),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('orders_empty_state')), findsOneWidget);
    expect(find.text('Todavía no hay pedidos'), findsOneWidget);
  });

  testWidgets('muestra el error y permite reintentar', (tester) async {
    final orders = createOrders();
    orders.watchError = StateError('base caída');

    await tester.pumpWidget(
      buildOrdersApp(dependencies: fakeOrdersDependencies(orders: orders)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('orders_error_state')), findsOneWidget);
    expect(find.text('No se pudieron cargar los pedidos'), findsOneWidget);

    orders.watchError = null;
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('orders_empty_state')), findsOneWidget);
    expect(orders.watchCalls, 2);
  });

  testWidgets('el botón de refresco pide actualizar al repositorio', (
    tester,
  ) async {
    final orders = createOrders();

    await tester.pumpWidget(
      buildOrdersApp(dependencies: fakeOrdersDependencies(orders: orders)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('orders_refresh_button')));
    await tester.pumpAndSettle();

    expect(orders.refreshCalls, 1);
  });

  testWidgets('tocar un pedido avisa cuál se seleccionó', (tester) async {
    final orders = createOrders(initial: [sampleOrder]);
    Order? selected;

    await tester.pumpWidget(
      buildOrdersApp(
        dependencies: fakeOrdersDependencies(orders: orders),
        home: OrdersScreen(onOrderSelected: (order) => selected = order),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('order_tile_ORD-101')));
    await tester.pumpAndSettle();

    expect(selected?.orderNumber, 'ORD-101');
  });

  testWidgets('un cambio en el historial se refleja al emitirse', (
    tester,
  ) async {
    final orders = createOrders();

    await tester.pumpWidget(
      buildOrdersApp(dependencies: fakeOrdersDependencies(orders: orders)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('orders_empty_state')), findsOneWidget);

    orders.emit([sampleOrder]);
    await tester.pumpAndSettle();

    expect(find.text('ORD-101'), findsOneWidget);
    expect(find.byKey(const Key('orders_empty_state')), findsNothing);
  });

  group('pedidos de la cola local', () {
    PendingOperation queued({
      required String key,
      PendingOperationStatus status = PendingOperationStatus.pending,
      String? lastError,
    }) => PendingOperation(
      id: key.hashCode,
      type: 'CREATE_ORDER',
      payload: '{"productCode":"PROD-001","quantity":2}',
      idempotencyKey: key,
      createdAt: DateTime(2026, 12, 17, 9),
      lastError: lastError,
      status: status,
    );

    testWidgets('un pendiente no ofrece restaurar ni descartar', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildOrdersApp(
          dependencies: fakeOrdersDependencies(
            pendingOperations: Stream.value([queued(key: 'k-pending')]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pendiente de sincronizar'), findsOneWidget);
      expect(find.text('PROD-001 × 2'), findsOneWidget);
      expect(
        find.byKey(const Key('pending_order_restore_k-pending')),
        findsNothing,
      );
    });

    testWidgets('un rechazado muestra el motivo y permite restaurarlo', (
      tester,
    ) async {
      final restored = <String>[];
      final discarded = <int>[];
      final rejected = queued(
        key: 'k-rejected',
        status: PendingOperationStatus.failed,
        lastError: 'Stock insuficiente',
      );
      await tester.pumpWidget(
        buildOrdersApp(
          dependencies: fakeOrdersDependencies(
            pendingOperations: Stream.value([rejected]),
          ),
          // En la app la pantalla vive dentro del Scaffold del shell.
          home: const Scaffold(body: OrdersScreen()),
          overrides: [
            pendingOrderActionsProvider.overrideWithValue(
              PendingOrderActions(
                restoreLine: ({required productCode, required quantity}) async =>
                    restored.add('$productCode×$quantity'),
                discard: (id) async => discarded.add(id),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Rechazado por el servidor'), findsOneWidget);
      expect(find.text('Motivo: Stock insuficiente'), findsOneWidget);

      await tester.tap(find.byKey(const Key('pending_order_restore_k-rejected')));
      await tester.pumpAndSettle();

      expect(restored, ['PROD-001×2']);
      expect(discarded, [rejected.id]);
      expect(find.text('Producto devuelto al carrito.'), findsOneWidget);
    });

    testWidgets('descartar un rechazado no toca el carrito', (tester) async {
      final restored = <String>[];
      final discarded = <int>[];
      final rejected = queued(
        key: 'k-discard',
        status: PendingOperationStatus.failed,
        lastError: 'Producto no disponible',
      );
      await tester.pumpWidget(
        buildOrdersApp(
          dependencies: fakeOrdersDependencies(
            pendingOperations: Stream.value([rejected]),
          ),
          // En la app la pantalla vive dentro del Scaffold del shell.
          home: const Scaffold(body: OrdersScreen()),
          overrides: [
            pendingOrderActionsProvider.overrideWithValue(
              PendingOrderActions(
                restoreLine: ({required productCode, required quantity}) async =>
                    restored.add(productCode),
                discard: (id) async => discarded.add(id),
              ),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('pending_order_discard_k-discard')));
      await tester.pumpAndSettle();

      expect(restored, isEmpty);
      expect(discarded, [rejected.id]);
    });
  });
}
