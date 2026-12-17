import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/local/product_dao.dart';
import 'package:sdcc_mobile/data/models/product.dart';

import '../data/cart_storage.dart';
import '../domain/cart.dart';

/// Almacén del carrito; los tests lo sustituyen por un fake en memoria.
final cartStorageProvider = Provider<CartStorage>(
  (ref) => SharedPreferencesCartStorage(),
);

/// ¿Quedó en la cola local alguna operación del checkout indicado?
///
/// Abstracción para reconciliar el carrito al arrancar sin acoplar el carrito
/// a SQLite; los tests la sustituyen.
typedef PendingCheckoutLookup = Future<bool> Function(String checkoutId);

final pendingCheckoutLookupProvider = Provider<PendingCheckoutLookup>((ref) {
  return (checkoutId) async {
    final database = await ref.read(appDatabaseProvider).database;
    return PendingOperationDao(database).hasCheckout(checkoutId);
  };
});

/// Producto del catálogo local por código, o `null` si no está en caché.
///
/// Lo usa [CartController.restoreLine] para recuperar nombre y precio de una
/// línea que vuelve de la cola; los tests la sustituyen.
typedef CartProductLookup = Future<Product?> Function(String productCode);

final cartProductLookupProvider = Provider<CartProductLookup>((ref) {
  return (productCode) async {
    final database = await ref.read(appDatabaseProvider).database;
    return ProductDao(database).findByCode(productCode);
  };
});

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
    final load = _loadFuture = _loadReconciled();
    try {
      return await load;
    } catch (_) {
      // Sin almacén disponible: carrito vacío en memoria.
      return const Cart();
    }
  }

  /// Carga el carrito y, si la app se cerró a mitad de un checkout cuyas
  /// líneas ya están en la cola local, lo vacía para no duplicar el pedido.
  Future<Cart> _loadReconciled() async {
    final storage = ref.read(cartStorageProvider);
    final cart = await storage.load();
    final checkoutId = await storage.loadCheckoutInProgress();
    if (checkoutId == null) return cart;
    try {
      final queued = await ref.read(pendingCheckoutLookupProvider)(checkoutId);
      if (queued) {
        await storage.save(const Cart());
        return const Cart();
      }
      return cart;
    } finally {
      await storage.saveCheckoutInProgress(null);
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

  /// Vacía el carrito (pedido confirmado o ya registrado en la cola local).
  Future<void> clear() => _update((cart) => cart.clear());

  /// Devuelve al carrito [quantity] unidades de [productCode] (por ejemplo,
  /// de un pedido que el servidor rechazó).
  ///
  /// Nombre y precio salen del catálogo local; si el producto ya no está en
  /// caché, la línea se muestra con su código y el precio se actualizará al
  /// volver a añadirlo desde el catálogo. El servidor calcula el importe real.
  Future<void> restoreLine({
    required String productCode,
    required int quantity,
  }) async {
    if (quantity <= 0) return;
    final product =
        await ref.read(cartProductLookupProvider)(productCode) ??
        Product(
          productCode: productCode,
          name: productCode,
          stock: quantity,
          unitPrice: 0,
        );
    await _update((cart) => cart.addItem(product, quantity: quantity));
  }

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
