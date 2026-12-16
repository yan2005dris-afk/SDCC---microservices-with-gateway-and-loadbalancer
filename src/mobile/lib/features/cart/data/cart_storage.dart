import 'package:shared_preferences/shared_preferences.dart';

import '../domain/cart.dart';

/// Persistencia local del carrito entre reinicios.
abstract interface class CartStorage {
  Future<Cart> load();

  Future<void> save(Cart cart);
}

/// Almacenamiento del carrito en [SharedPreferences] como JSON.
class SharedPreferencesCartStorage implements CartStorage {
  static const String storageKey = 'cart.items.v1';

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
}
