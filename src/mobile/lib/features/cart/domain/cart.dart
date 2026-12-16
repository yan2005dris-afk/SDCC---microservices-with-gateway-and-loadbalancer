import 'dart:convert';

import 'package:sdcc_mobile/data/models/product.dart';

/// Línea del carrito: un producto con su precio unitario y su cantidad.
///
/// Guarda nombre y precio en el momento de agregarlo para que el carrito se
/// pueda mostrar (y sobreviva a un reinicio) sin volver a consultar el
/// catálogo.
class CartItem {
  const CartItem({
    required this.productCode,
    required this.name,
    required this.unitPrice,
    required this.quantity,
  });

  /// Crea la línea desde el producto del catálogo.
  factory CartItem.fromProduct(Product product, {int quantity = 1}) => CartItem(
    productCode: product.productCode,
    name: product.name,
    unitPrice: product.unitPrice,
    quantity: quantity,
  );

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
    productCode: json['productCode'] as String? ?? '',
    name: json['name'] as String? ?? '',
    unitPrice: (json['unitPrice'] as num?)?.toDouble() ?? 0,
    quantity: (json['quantity'] as num?)?.toInt() ?? 0,
  );

  final String productCode;
  final String name;
  final double unitPrice;
  final int quantity;

  /// Importe de la línea (`precio unitario × cantidad`).
  double get subtotal => unitPrice * quantity;

  CartItem copyWith({String? name, double? unitPrice, int? quantity}) =>
      CartItem(
        productCode: productCode,
        name: name ?? this.name,
        unitPrice: unitPrice ?? this.unitPrice,
        quantity: quantity ?? this.quantity,
      );

  Map<String, dynamic> toJson() => {
    'productCode': productCode,
    'name': name,
    'unitPrice': unitPrice,
    'quantity': quantity,
  };
}

/// Carrito inmutable: cada operación devuelve una instancia nueva.
class Cart {
  const Cart({this.items = const []});

  /// Reconstruye el carrito desde el JSON persistido; un texto inválido o
  /// ausente produce un carrito vacío (nunca rompe el arranque).
  factory Cart.fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return const Cart();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const Cart();
      final items = <CartItem>[];
      for (final entry in decoded) {
        if (entry is! Map<String, dynamic>) continue;
        final item = CartItem.fromJson(entry);
        if (item.quantity > 0) items.add(item);
      }
      return Cart(items: items);
    } on FormatException {
      return const Cart();
    }
  }

  final List<CartItem> items;

  bool get isEmpty => items.isEmpty;

  /// Unidades totales (lo que muestra el badge de la tab bar).
  int get itemCount => items.fold(0, (sum, item) => sum + item.quantity);

  /// Importe total del carrito.
  double get total => items.fold(0, (sum, item) => sum + item.subtotal);

  /// Línea de [productCode], o `null` si no está en el carrito.
  CartItem? itemByCode(String productCode) {
    for (final item in items) {
      if (item.productCode == productCode) return item;
    }
    return null;
  }

  /// Agrega [product]; si ya estaba, suma la cantidad y actualiza sus datos.
  Cart addItem(Product product, {int quantity = 1}) {
    if (quantity <= 0) return this;
    final existing = itemByCode(product.productCode);
    if (existing == null) {
      return Cart(
        items: [
          ...items,
          CartItem.fromProduct(product, quantity: quantity),
        ],
      );
    }
    return updateQuantity(
      product.productCode,
      existing.quantity + quantity,
      name: product.name,
      unitPrice: product.unitPrice,
    );
  }

  /// Fija la cantidad de [productCode]; `0` o menos quita la línea.
  Cart updateQuantity(
    String productCode,
    int quantity, {
    String? name,
    double? unitPrice,
  }) {
    if (quantity <= 0) return remove(productCode);
    return Cart(
      items: [
        for (final item in items)
          if (item.productCode == productCode)
            item.copyWith(name: name, unitPrice: unitPrice, quantity: quantity)
          else
            item,
      ],
    );
  }

  /// Quita la línea de [productCode].
  Cart remove(String productCode) => Cart(
    items: [
      for (final item in items)
        if (item.productCode != productCode) item,
    ],
  );

  /// Carrito vacío (se usa solo tras confirmar el pedido).
  Cart clear() => const Cart();

  /// JSON que se persiste entre reinicios.
  String toJsonString() =>
      jsonEncode([for (final item in items) item.toJson()]);
}
