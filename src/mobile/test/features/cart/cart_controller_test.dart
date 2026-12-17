import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';
import 'package:sdcc_mobile/features/cart/domain/cart.dart';

import 'support/cart_fakes.dart';

void main() {
  late FakeCartStorage storage;

  ProviderContainer createContainer({Cart saved = const Cart()}) {
    storage = FakeCartStorage(saved);
    final container = ProviderContainer(
      overrides: [cartStorageProvider.overrideWithValue(storage)],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('carga y persistencia', () {
    test('sin nada guardado arranca vacío', () async {
      final container = createContainer();

      final cart = await container.read(cartControllerProvider.future);

      expect(cart.isEmpty, isTrue);
      expect(cart.total, 0);
    });

    test('restaura el carrito guardado entre reinicios', () async {
      final container = createContainer(saved: sampleCart());

      final cart = await container.read(cartControllerProvider.future);

      expect(cart.items.map((item) => item.productCode), [
        'PROD-001',
        'PROD-002',
      ]);
      expect(cart.itemCount, 3);
      expect(cart.total, closeTo(3849.97, 0.001));
    });

    test('si la carga falla arranca vacío y sigue usable', () async {
      final container = createContainer();
      storage.loadError = StateError('sin almacén');

      final cart = await container.read(cartControllerProvider.future);
      expect(cart.isEmpty, isTrue);

      await container.read(cartControllerProvider.notifier).add(laptop);
      expect(container.read(cartControllerProvider).value?.itemCount, 1);
    });

    test('cada cambio se persiste en el almacén', () async {
      final container = createContainer();
      await container.read(cartControllerProvider.future);

      await container.read(cartControllerProvider.notifier).add(laptop);

      expect(storage.saves, 1);
      expect(storage.cart.itemByCode('PROD-001')?.quantity, 1);
    });

    test('si falla la persistencia el carrito sigue en memoria', () async {
      final container = createContainer();
      await container.read(cartControllerProvider.future);
      storage.saveError = StateError('disco lleno');

      await container.read(cartControllerProvider.notifier).add(laptop);

      expect(container.read(cartControllerProvider).value?.itemCount, 1);
    });
  });

  group('operaciones', () {
    late ProviderContainer container;

    setUp(() async {
      container = createContainer();
      await container.read(cartControllerProvider.future);
    });

    Cart current() => container.read(cartControllerProvider).requireValue;
    CartController controller() =>
        container.read(cartControllerProvider.notifier);

    test('agregar el mismo producto suma cantidades', () async {
      await controller().add(laptop, quantity: 2);
      await controller().add(laptop, quantity: 1);

      expect(current().items, hasLength(1));
      expect(current().itemByCode('PROD-001')?.quantity, 3);
      expect(current().total, closeTo(5699.97, 0.001));
    });

    test('setQuantity cambia la cantidad y recalcula el total', () async {
      await controller().add(laptop, quantity: 2);

      await controller().setQuantity('PROD-001', 5);

      expect(current().itemByCode('PROD-001')?.quantity, 5);
      expect(current().total, closeTo(9499.95, 0.001));
    });

    test('setQuantity en cero quita la línea', () async {
      await controller().add(laptop);

      await controller().setQuantity('PROD-001', 0);

      expect(current().isEmpty, isTrue);
    });

    test('increment y decrement respetan el mínimo de una unidad', () async {
      await controller().add(laptop);

      await controller().increment('PROD-001');
      expect(current().itemByCode('PROD-001')?.quantity, 2);

      await controller().decrement('PROD-001');
      expect(current().itemByCode('PROD-001')?.quantity, 1);

      await controller().decrement('PROD-001');
      expect(current().itemByCode('PROD-001')?.quantity, 1);
    });

    test('remove quita la línea y persiste el carrito restante', () async {
      await controller().add(laptop);
      await controller().add(keyboard);

      await controller().remove('PROD-001');

      expect(current().items.map((item) => item.productCode), ['PROD-002']);
      expect(storage.cart.itemByCode('PROD-001'), isNull);
    });

    test('clear vacía el carrito', () async {
      await controller().add(laptop);
      await controller().add(keyboard);

      await controller().clear();

      expect(current().isEmpty, isTrue);
      expect(storage.cart.isEmpty, isTrue);
    });
  });

  group('reconciliación tras un checkout interrumpido', () {
    ProviderContainer containerWith({required bool queued}) {
      storage = FakeCartStorage(const Cart().addItem(laptop))
        ..checkoutInProgress = 'checkout-1';
      final container = ProviderContainer(
        overrides: [
          cartStorageProvider.overrideWithValue(storage),
          pendingCheckoutLookupProvider.overrideWithValue(
            (id) async => queued && id == 'checkout-1',
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('si las líneas ya están en la cola, vacía el carrito', () async {
      final container = containerWith(queued: true);

      final cart = await container.read(cartControllerProvider.future);

      expect(cart.isEmpty, isTrue);
      expect(storage.cart.isEmpty, isTrue);
      expect(storage.checkoutInProgress, isNull);
    });

    test('si no llegaron a la cola, conserva el carrito', () async {
      final container = containerWith(queued: false);

      final cart = await container.read(cartControllerProvider.future);

      expect(cart.isEmpty, isFalse);
      expect(storage.checkoutInProgress, isNull);
    });
  });

  group('restaurar una línea de un pedido rechazado', () {
    ProviderContainer containerWith({Product? cached}) {
      storage = FakeCartStorage(const Cart());
      final container = ProviderContainer(
        overrides: [
          cartStorageProvider.overrideWithValue(storage),
          cartProductLookupProvider.overrideWithValue((code) async => cached),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('usa nombre y precio del catálogo local', () async {
      final container = containerWith(cached: laptop);
      await container.read(cartControllerProvider.future);

      await container
          .read(cartControllerProvider.notifier)
          .restoreLine(productCode: laptop.productCode, quantity: 2);

      final item = storage.cart.itemByCode(laptop.productCode);
      expect(item?.quantity, 2);
      expect(item?.name, laptop.name);
      expect(item?.unitPrice, laptop.unitPrice);
    });

    test('sin catálogo en caché conserva la línea con su código', () async {
      final container = containerWith();
      await container.read(cartControllerProvider.future);

      await container
          .read(cartControllerProvider.notifier)
          .restoreLine(productCode: 'PROD-999', quantity: 1);

      final item = storage.cart.itemByCode('PROD-999');
      expect(item?.quantity, 1);
      expect(item?.name, 'PROD-999');
    });
  });
}
