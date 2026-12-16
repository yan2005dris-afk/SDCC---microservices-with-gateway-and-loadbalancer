import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/data/models/product.dart';

import '../data/cart_storage.dart';
import '../domain/cart.dart';

/// Almacén del carrito; los tests lo sustituyen por un fake en memoria.
final cartStorageProvider = Provider<CartStorage>(
  (ref) => SharedPreferencesCartStorage(),
);

/// Carrito de la app, cargado desde el almacén local y persistido al cambiar.
final cartControllerProvider = AsyncNotifierProvider<CartController, Cart>(
  CartController.new,
);

/// Unidades en el carrito (badge de la tab bar); 0 mientras carga o falla.
final cartItemCountProvider = Provider<int>(
  (ref) => ref.watch(cartControllerProvider).value?.itemCount ?? 0,
);

/// Estado y operaciones del carrito.
///
/// Cada cambio actualiza el estado en memoria y después persiste el carrito
/// completo. Si la persistencia falla, el carrito sigue usable en memoria: es
/// un dato recalculable, no una escritura de negocio.
class CartController extends AsyncNotifier<Cart> {
  Future<Cart>? _loadFuture;

  @override
  Future<Cart> build() async {
    final load = _loadFuture = ref.read(cartStorageProvider).load();
    try {
      return await load;
    } catch (_) {
      // Sin almacén disponible: carrito vacío en memoria.
      return const Cart();
    }
  }

  /// Agrega [product]; si ya estaba, suma la cantidad.
  Future<void> add(Product product, {int quantity = 1}) =>
      _update((cart) => cart.addItem(product, quantity: quantity));

  /// Fija la cantidad de una línea (`0` o menos la quita).
  Future<void> setQuantity(String productCode, int quantity) =>
      _update((cart) => cart.updateQuantity(productCode, quantity));

  /// Suma una unidad a la línea.
  Future<void> increment(String productCode) =>
      _update((cart) => _changeQuantity(cart, productCode, 1));

  /// Resta una unidad a la línea, sin bajar de 1 (para quitar está [remove]).
  Future<void> decrement(String productCode) =>
      _update((cart) => _changeQuantity(cart, productCode, -1));

  /// Quita la línea completa.
  Future<void> remove(String productCode) =>
      _update((cart) => cart.remove(productCode));

  /// Vacía el carrito (solo tras un pedido confirmado).
  Future<void> clear() => _update((cart) => cart.clear());

  static Cart _changeQuantity(Cart cart, String productCode, int delta) {
    final item = cart.itemByCode(productCode);
    if (item == null) return cart;
    final quantity = item.quantity + delta;
    return quantity < 1 ? cart : cart.updateQuantity(productCode, quantity);
  }

  /// Carrito actual; si la carga inicial aún no terminó, la espera para no
  /// perder el cambio del usuario.
  Future<Cart> _current() async {
    final value = state.value;
    if (value != null) return value;
    try {
      return await _loadFuture ?? const Cart();
    } catch (_) {
      return const Cart();
    }
  }

  Future<void> _update(Cart Function(Cart) transform) async {
    final next = transform(await _current());
    state = AsyncData(next);
    try {
      await ref.read(cartStorageProvider).save(next);
    } catch (_) {
      // La persistencia es best effort: el carrito sigue en memoria.
    }
  }
}
