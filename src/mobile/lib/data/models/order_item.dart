import 'json_helpers.dart';

/// Línea de un pedido (`order_items` en la API y en SQLite).
///
/// [orderId] no viene en el JSON de la API: lo asigna el [Order] al que
/// pertenece la línea (o el DAO al persistirla).
class OrderItem {
  const OrderItem({
    this.id,
    this.orderId,
    required this.productCode,
    required this.productName,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
  });

  factory OrderItem.fromJson(Map<String, dynamic> json, {int? orderId}) =>
      OrderItem(
        id: asIntOrNull(json['id']),
        orderId: orderId,
        productCode: json['productCode'] as String? ?? '',
        productName: json['productName'] as String? ?? '',
        quantity: asInt(json['quantity']),
        unitPrice: asDouble(json['unitPrice']),
        subtotal: asDouble(json['subtotal']),
      );

  factory OrderItem.fromRow(Map<String, Object?> row) => OrderItem(
        id: asIntOrNull(row['id']),
        orderId: asIntOrNull(row['order_id']),
        productCode: row['product_code'] as String? ?? '',
        productName: row['product_name'] as String? ?? '',
        quantity: asInt(row['quantity']),
        unitPrice: asDouble(row['unit_price']),
        subtotal: asDouble(row['subtotal']),
      );

  final int? id;
  final int? orderId;
  final String productCode;
  final String productName;
  final int quantity;
  final double unitPrice;
  final double subtotal;

  /// Fila para `order_items`; [orderId] permite fijar el dueño al guardar un
  /// pedido completo.
  Map<String, Object?> toMap({int? orderId}) => {
        'id': id,
        'order_id': orderId ?? this.orderId,
        'product_code': productCode,
        'product_name': productName,
        'quantity': quantity,
        'unit_price': unitPrice,
        'subtotal': subtotal,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'productCode': productCode,
        'productName': productName,
        'quantity': quantity,
        'unitPrice': unitPrice,
        'subtotal': subtotal,
      };
}
