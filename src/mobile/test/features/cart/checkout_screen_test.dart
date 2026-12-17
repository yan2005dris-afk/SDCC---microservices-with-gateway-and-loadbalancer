import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';
import 'package:sdcc_mobile/features/cart/application/checkout_controller.dart';
import 'package:sdcc_mobile/features/cart/domain/cart.dart';
import 'package:sdcc_mobile/features/cart/presentation/checkout_screen.dart';

import 'support/cart_fakes.dart';

void main() {
  late FakeCartStorage storage;
  late FakeOrderRepository repository;

  Widget buildCheckout({
    Cart saved = const Cart(),
    FakeOrderRepository? orderRepository,
  }) {
    storage = FakeCartStorage(saved);
    repository = orderRepository ?? FakeOrderRepository();
    return ProviderScope(
      overrides: [
        cartStorageProvider.overrideWithValue(storage),
        checkoutOrderRepositoryProvider.overrideWith((ref) async => repository),
      ],
      child: MaterialApp(theme: AppTheme.light, home: const CheckoutScreen()),
    );
  }

  Future<void> tapConfirm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('checkout_confirm_button')));
    await tester.pumpAndSettle();
  }

  testWidgets('confirmado: muestra la confirmación y vacía el carrito', (
    tester,
  ) async {
    final repository = FakeOrderRepository(
      onCreate: (_, __) => OrderConfirmed(fakeOrder()),
    );
    await tester.pumpWidget(
      buildCheckout(
        saved: const Cart().addItem(laptop),
        orderRepository: repository,
      ),
    );
    await tester.pumpAndSettle();

    await tapConfirm(tester);

    expect(find.byKey(const Key('checkout_result_confirmed')), findsOneWidget);
    expect(find.text('Pedido confirmado'), findsOneWidget);
    expect(find.textContaining('ORD-201'), findsOneWidget);
    expect(storage.cart.isEmpty, isTrue);
  });

  testWidgets(
    'pendiente: registra el pedido sin afirmar que exista y vacía el carrito',
    (tester) async {
      final repository = FakeOrderRepository(
        onCreate: (_, __) => OrderPending(
          fakePendingOperation(lastError: 'El servidor no está disponible.'),
        ),
      );
      await tester.pumpWidget(
        buildCheckout(
          saved: const Cart().addItem(laptop),
          orderRepository: repository,
        ),
      );
      await tester.pumpAndSettle();

      await tapConfirm(tester);

      expect(find.byKey(const Key('checkout_result_pending')), findsOneWidget);
      expect(
        find.text('Pedido registrado · pendiente de sincronizar'),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('checkout_pending_view_orders')),
        findsOneWidget,
      );
      expect(
        find.textContaining('El servidor no está disponible.'),
        findsOneWidget,
      );
      // La palabra «creado» no puede aparecer en un resultado pendiente.
      expect(find.textContaining('creado'), findsNothing);
      expect(find.byKey(const Key('checkout_result_confirmed')), findsNothing);
      // La línea ya está en la cola durable: conservarla permitiría duplicar.
      expect(storage.cart.isEmpty, isTrue);
      // El diario de recuperación se cierra al terminar el checkout.
      expect(storage.checkoutInProgress, isNull);
    },
  );

  testWidgets(
    'rechazado: muestra el mensaje del servidor y conserva el carrito',
    (tester) async {
      final repository = FakeOrderRepository(
        onCreate: (_, __) =>
            const OrderRejected('Stock insuficiente para PROD-001'),
      );
      await tester.pumpWidget(
        buildCheckout(
          saved: const Cart().addItem(laptop),
          orderRepository: repository,
        ),
      );
      await tester.pumpAndSettle();

      await tapConfirm(tester);

      expect(find.byKey(const Key('checkout_result_rejected')), findsOneWidget);
      expect(find.text('Pedido rechazado'), findsOneWidget);
      expect(find.text('Stock insuficiente para PROD-001'), findsOneWidget);
      expect(storage.cart.isEmpty, isFalse);
    },
  );

  testWidgets('muestra la carga mientras espera la respuesta', (tester) async {
    final repository = FakeOrderRepository(
      onCreate: (_, __) => OrderConfirmed(fakeOrder()),
    )..gate = Completer<CreateOrderResult>();
    await tester.pumpWidget(
      buildCheckout(
        saved: const Cart().addItem(laptop),
        orderRepository: repository,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('checkout_confirm_button')));
    await tester.pump();

    expect(find.byKey(const Key('checkout_loading')), findsOneWidget);
    expect(find.byKey(const Key('checkout_result_confirmed')), findsNothing);

    repository.gate!.complete(OrderConfirmed(fakeOrder()));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('checkout_result_confirmed')), findsOneWidget);
  });

  testWidgets(
    'error remoto: lo muestra, conserva el carrito y permite reintentar',
    (tester) async {
      final repository = FakeOrderRepository()
        ..createError = StateError('fallo inesperado');
      await tester.pumpWidget(
        buildCheckout(
          saved: const Cart().addItem(laptop),
          orderRepository: repository,
        ),
      );
      await tester.pumpAndSettle();

      await tapConfirm(tester);

      expect(find.byKey(const Key('checkout_result_error')), findsOneWidget);
      expect(find.byKey(const Key('checkout_error_message')), findsOneWidget);
      expect(storage.cart.isEmpty, isFalse);

      // La parte local sigue: al reintentar con el remoto recuperado, confirma.
      repository
        ..createError = null
        ..onCreate = (_, __) => OrderConfirmed(fakeOrder());
      await tester.tap(find.byKey(const Key('checkout_retry_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('checkout_result_confirmed')),
        findsOneWidget,
      );
      expect(storage.cart.isEmpty, isTrue);
    },
  );

  testWidgets('varias líneas: envía cada producto y vacía al confirmar todas', (
    tester,
  ) async {
    final repository = FakeOrderRepository(
      onCreate: (productCode, quantity) => OrderConfirmed(
        fakeOrder(
          id: productCode == 'PROD-001' ? 201 : 202,
          orderNumber: productCode == 'PROD-001' ? 'ORD-201' : 'ORD-202',
        ),
      ),
    );
    await tester.pumpWidget(
      buildCheckout(saved: sampleCart(), orderRepository: repository),
    );
    await tester.pumpAndSettle();

    await tapConfirm(tester);

    expect(repository.calls, [
      (productCode: 'PROD-001', quantity: 2),
      (productCode: 'PROD-002', quantity: 1),
    ]);
    expect(find.byKey(const Key('checkout_result_confirmed')), findsOneWidget);
    expect(find.textContaining('ORD-201'), findsOneWidget);
    expect(find.textContaining('ORD-202'), findsOneWidget);
    expect(storage.cart.isEmpty, isTrue);
  });

  testWidgets('varias líneas: confirmada + pendiente vacían el carrito', (
    tester,
  ) async {
    var calls = 0;
    final repository = FakeOrderRepository(
      onCreate: (_, __) {
        calls++;
        return calls == 1
            ? OrderConfirmed(fakeOrder())
            : OrderPending(fakePendingOperation());
      },
    );
    await tester.pumpWidget(
      buildCheckout(saved: sampleCart(), orderRepository: repository),
    );
    await tester.pumpAndSettle();

    await tapConfirm(tester);

    expect(find.byKey(const Key('checkout_result_pending')), findsOneWidget);
    expect(storage.cart.isEmpty, isTrue);
  });

  testWidgets('carrito vacío: no ofrece confirmar', (tester) async {
    await tester.pumpWidget(buildCheckout());
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('checkout_confirm_button')), findsNothing);
    expect(find.byKey(const Key('checkout_empty_state')), findsOneWidget);
  });
}
