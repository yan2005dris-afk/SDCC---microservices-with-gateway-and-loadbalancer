import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/product_repository.dart';
import 'package:sdcc_mobile/features/cart/application/cart_controller.dart';
import 'package:sdcc_mobile/features/catalog/application/catalog_providers.dart';

import '../cart/support/cart_fakes.dart' show FakeCartStorage;
import 'support/catalog_fakes.dart';

/// Pruebas del cableado de la feature de catálogo: el provider que reenvía el
/// stream del repositorio y el punto de integración con el carrito.
void main() {
  test('productsStateProvider reenvía la caché y los cambios', () async {
    final repository = FakeProductRepository(
      initial: const ProductsState(items: [laptop], source: DataSource.cache),
    );
    addTearDown(repository.dispose);
    final container = ProviderContainer(
      overrides: [
        productRepositoryProvider.overrideWithValue(AsyncValue.data(repository)),
      ],
    );
    addTearDown(container.dispose);

    final states = <ProductsState>[];
    container.listen(productsStateProvider, (_, next) {
      final value = next.value;
      if (value != null) states.add(value);
    }, fireImmediately: true);
    await waitUntil(() => states.isNotEmpty);
    expect(states.last.items.single.productCode, laptop.productCode);

    repository.emit(
      const ProductsState(items: [laptop, keyboard], source: DataSource.remote),
    );
    await waitUntil(() => states.last.items.length == 2);

    expect(states.last.source, DataSource.remote);
  });

  test('productsStateProvider propaga el error del repositorio', () async {
    final container = ProviderContainer(
      overrides: [
        productRepositoryProvider.overrideWithValue(
          AsyncValue<ProductRepository>.error(
            const NetworkException(),
            StackTrace.empty,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    final errors = <Object>[];
    container.listen(productsStateProvider, (_, next) {
      if (next.hasError) errors.add(next.error!);
    }, fireImmediately: true);
    await waitUntil(() => errors.isNotEmpty);

    expect(errors.single, isA<NetworkException>());
  });

  test('onAddToCart agrega el producto al carrito', () async {
    final container = ProviderContainer(
      overrides: [cartStorageProvider.overrideWithValue(FakeCartStorage())],
    );
    addTearDown(container.dispose);
    await container.read(cartControllerProvider.future);

    await container.read(onAddToCartProvider)(laptop, 2);

    final cart = container.read(cartControllerProvider).value!;
    expect(cart.itemByCode(laptop.productCode)?.quantity, 2);
  });
}

/// Espera hasta que [condition] se cumpla; falla el test si no ocurre.
Future<void> waitUntil(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await pumpEventQueue(times: 1);
  }
  expect(condition(), isTrue, reason: 'La condición no se cumplió a tiempo');
}
