import 'dart:async';

import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/repositories/order_repository.dart';
import 'package:sdcc_mobile/data/repositories/pending_operation_types.dart';
import 'package:sdcc_mobile/features/cart/data/cart_storage.dart';
import 'package:sdcc_mobile/features/cart/domain/cart.dart';

/// Almacén del carrito en memoria, con errores y contador de guardados.
class FakeCartStorage implements CartStorage {
  FakeCartStorage([this.cart = const Cart()]);

  Cart cart;
  int saves = 0;
  Object? loadError;
  Object? saveError;

  @override
  Future<Cart> load() async {
    final error = loadError;
    if (error != null) throw error;
    return cart;
  }

  @override
  Future<void> save(Cart value) async {
    saves++;
    final error = saveError;
    if (error != null) throw error;
    cart = value;
  }

  String? checkoutInProgress;

  @override
  Future<String?> loadCheckoutInProgress() async => checkoutInProgress;

  @override
  Future<void> saveCheckoutInProgress(String? checkoutId) async {
    checkoutInProgress = checkoutId;
  }
}

/// Repositorio de pedidos falso: controla resultados, errores y espera.
class FakeOrderRepository implements OrderRepository {
  FakeOrderRepository({this.onCreate});

  /// Decide el resultado por línea; por defecto lanza si no se configura.
  CreateOrderResult Function(String productCode, int quantity)? onCreate;

  /// Error inesperado del remoto (la UI debe mostrarlo y permitir reintentar).
  Object? createError;

  /// Si se define, la creación espera a que se complete (prueba de carga).
  Completer<CreateOrderResult>? gate;

  final List<({String productCode, int quantity})> calls = [];

  @override
  Future<CreateOrderResult> createOrder({
    required String productCode,
    required int quantity,
    String? checkoutId,
  }) async {
    calls.add((productCode: productCode, quantity: quantity));
    final blocker = gate;
    if (blocker != null) return blocker.future;
    final error = createError;
    if (error != null) throw error;
    final handler = onCreate;
    if (handler == null) {
      throw StateError('Falta onCreate en FakeOrderRepository');
    }
    return handler(productCode, quantity);
  }

  @override
  Stream<List<Order>> watchOrders() => const Stream.empty();

  @override
  Future<void> refresh() async {}
}

const laptop = Product(
  productCode: 'PROD-001',
  name: 'Laptop Pro 16',
  description: 'Laptop de 16 pulgadas',
  stock: 10,
  unitPrice: 1899.99,
);

const keyboard = Product(
  productCode: 'PROD-002',
  name: 'Teclado mecánico',
  stock: 5,
  unitPrice: 49.99,
);

/// Carrito de prueba con [laptop] ×2 y [keyboard] ×1 (total 3849.97).
Cart sampleCart() {
  var cart = const Cart().addItem(laptop, quantity: 2);
  cart = cart.addItem(keyboard);
  return cart;
}

Order fakeOrder({
  int id = 201,
  String? orderNumber = 'ORD-201',
  double totalAmount = 1899.99,
}) => Order(
  id: id,
  orderNumber: orderNumber,
  customerName: 'Usuario Demo',
  status: 'CONFIRMED',
  totalAmount: totalAmount,
);

PendingOperation fakePendingOperation({
  String productCode = 'PROD-001',
  int quantity = 1,
  String idempotencyKey = 'key-1',
  String? lastError,
}) => PendingOperation(
  id: 7,
  type: PendingOperationType.createOrder,
  payload: '{"productCode":"$productCode","quantity":$quantity}',
  idempotencyKey: idempotencyKey,
  createdAt: DateTime.utc(2026, 1, 1),
  lastError: lastError,
);
