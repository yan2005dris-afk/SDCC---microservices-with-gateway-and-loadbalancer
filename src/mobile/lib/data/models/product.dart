import 'json_helpers.dart';

/// Producto del catálogo expuesto por `inventory-service`.
///
/// Es el contrato congelado del plan móvil: [productCode], [name],
/// [description], [stock] y [unitPrice]. La fecha de actualización no vive en
/// el modelo: se guarda por recurso en `sync_metadata` y por fila en
/// `products.updated_at` (la escribe el DAO).
class Product {
  const Product({
    required this.productCode,
    required this.name,
    this.description,
    required this.stock,
    required this.unitPrice,
  });

  /// Lee la respuesta de `GET /api/inventory/{productCode}`.
  factory Product.fromJson(Map<String, dynamic> json) => Product(
        productCode: json['productCode'] as String? ?? '',
        name: json['name'] as String? ?? '',
        description: json['description'] as String?,
        stock: asInt(json['stock']),
        unitPrice: asDouble(json['unitPrice']),
      );

  /// Reconstruye el producto desde una fila de la tabla `products`.
  factory Product.fromRow(Map<String, Object?> row) => Product(
        productCode: row['product_code'] as String? ?? '',
        name: row['name'] as String? ?? '',
        description: row['description'] as String?,
        stock: asInt(row['stock']),
        unitPrice: asDouble(row['unit_price']),
      );

  final String productCode;
  final String name;
  final String? description;
  final int stock;
  final double unitPrice;

  /// Fila para la tabla local `products`; `updated_at` lo añade el DAO.
  Map<String, Object?> toMap() => {
        'product_code': productCode,
        'name': name,
        'description': description,
        'stock': stock,
        'unit_price': unitPrice,
      };

  /// Representación con las mismas claves que la API.
  Map<String, dynamic> toJson() => {
        'productCode': productCode,
        'name': name,
        'description': description,
        'stock': stock,
        'unitPrice': unitPrice,
      };
}
