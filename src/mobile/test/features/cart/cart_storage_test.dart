import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sdcc_mobile/features/cart/data/cart_storage.dart';

import 'support/cart_fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('guarda el carrito y lo recupera en una instancia nueva', () async {
    final storage = SharedPreferencesCartStorage();
    await storage.save(sampleCart());

    // Otra instancia simula un reinicio de la app: lee lo persistido.
    final reloaded = await SharedPreferencesCartStorage().load();

    expect(reloaded.items.map((item) => item.productCode), [
      'PROD-001',
      'PROD-002',
    ]);
    expect(reloaded.itemCount, 3);
    expect(reloaded.total, closeTo(3849.97, 0.001));
  });

  test('un valor corrupto arranca con carrito vacío', () async {
    SharedPreferences.setMockInitialValues({
      SharedPreferencesCartStorage.storageKey: 'no-es-json',
    });

    final cart = await SharedPreferencesCartStorage().load();

    expect(cart.isEmpty, isTrue);
  });
}
