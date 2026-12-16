import 'json_helpers.dart';
import 'order_item.dart';

/// Pedido tal como lo devuelve `order-service`, con sus líneas.
///
/// [orderNumber] es opcional porque el listado del contrato de API puede venir
/// aplanado (sin número de pedido); el detalle y la creación sí lo traen.
/// [totalAmount] acepta también la clave `totalPrice` del listado.
class Order {
  const Order({
    required this.id,
    this.orderNumber,
    required this.customerName,
    required this.status,
    required this.totalAmount,
    this.createdAt,
    this.items = const [],
  });

  factory Order.fromJson(Map<String, dynamic> json) {
    final id = asInt(json['id']);
    final rawItems = json['items'];
    return Order(
      id: id,
      orderNumber: json['orderNumber'] as String?,
      customerName: json['customerName'] as String? ?? '',
      status: json['status'] as String? ?? '',
      totalAmount: asDouble(json['totalAmount'] ?? json['totalPrice']),
      createdAt: asDateTime(json['createdAt']),
      items: rawItems is List
          ? [
              for (final item in rawItems)
                if (item is Map)
                  OrderItem.fromJson(
                    Map<String, dynamic>.from(item),
                    orderId: id,
                  ),
            ]
          : const [],
    );
  }

  /// Reconstruye la cabecera desde `orders`; las líneas las adjunta el DAO.
  factory Order.fromRow(Map<String, Object?> row) => Order(
        id: asInt(row['id']),
        orderNumber: row['order_number'] as String?,
        customerName: row['customer_name'] as String? ?? '',
        status: row['status'] as String? ?? '',
        totalAmount: asDouble(row['total_amount']),
        createdAt: asDateTime(row['created_at']),
      );

  final int id;
  final String? orderNumber;
  final String customerName;
  final String status;
  final double totalAmount;
  final DateTime? createdAt;
  final List<OrderItem> items;

  Order copyWith({List<OrderItem>? items}) => Order(
        id: id,
        orderNumber: orderNumber,
        customerName: customerName,
        status: status,
        totalAmount: totalAmount,
        createdAt: createdAt,
        items: items ?? this.items,
      );

  /// Fila para la tabla local `orders` (las líneas van a `order_items`).
  Map<String, Object?> toMap() => {
        'id': id,
        'order_number': orderNumber,
        'customer_name': customerName,
        'status': status,
        'total_amount': totalAmount,
        'created_at': dateTimeToText(createdAt),
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'orderNumber': orderNumber,
        'customerName': customerName,
        'status': status,
        'totalAmount': totalAmount,
        'createdAt': dateTimeToText(createdAt),
        'items': [for (final item in items) item.toJson()],
      };
}
