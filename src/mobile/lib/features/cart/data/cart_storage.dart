import 'package:shared_preferences/shared_preferences.dart';

import '../domain/cart.dart';

/// Persistencia local del carrito entre reinicios.
abstract interface class CartStorage {
  Future<Cart> load();

  Future<void> save(Cart cart);

  /// Checkout en curso (diario de recuperación), o `null` si no hay ninguno.
  ///
  /// Se anota antes de encolar el pedido y se borra al terminar: si la app
  /// se cierra entre ambos pasos, al arrancar se reconcilia el carrito con la
  /// cola (el carrito vive aquí y la cola en SQLite, sin transacción común).
  Future<String?> loadCheckoutInProgress();

  Future<void> saveCheckoutInProgress(String? checkoutId);
}

/// Almacenamiento del carrito en [SharedPreferences] como JSON.
class SharedPreferencesCartStorage implements CartStorage {
  static const String storageKey = 'cart.items.v1';
  static const String checkoutKey = 'cart.checkoutInProgress.v1';

  @override
  Future<Cart> load() async {
    final prefs = await SharedPreferences.getInstance();
    return Cart.fromJsonString(prefs.getString(storageKey));
  }

  @override
  Future<void> save(Cart cart) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, cart.toJsonString());
  }

  @override
  Future<String?> loadCheckoutInProgress() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(checkoutKey);
  }

  @override
  Future<void> saveCheckoutInProgress(String? checkoutId) async {
    final prefs = await SharedPreferences.getInstance();
    if (checkoutId == null) {
      await prefs.remove(checkoutKey);
    } else {
      await prefs.setString(checkoutKey, checkoutId);
    }
  }
}
