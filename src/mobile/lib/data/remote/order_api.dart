import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/network/error_mapper.dart';
import 'package:sdcc_mobile/data/models/order.dart';

/// Datos mínimos para crear un pedido (`POST /api/orders`).
///
/// El precio no se envía: lo fija `inventory-service` al reservar stock.
class CreateOrderCommand {
  const CreateOrderCommand({
    required this.productCode,
    required this.quantity,
    this.customerName,
    this.customerEmail,
  });

  final String productCode;
  final int quantity;
  final String? customerName;
  final String? customerEmail;

  /// Cuerpo JSON que espera `order-service`.
  ///
  /// Omite los campos opcionales vacíos para que el backend aplique sus
  /// valores por defecto.
  Map<String, dynamic> toJson() => {
    if (customerName != null && customerName!.trim().isNotEmpty)
      'customerName': customerName,
    if (customerEmail != null && customerEmail!.trim().isNotEmpty)
      'customerEmail': customerEmail,
    'productCode': productCode,
    'quantity': quantity,
  };
}

/// Lecturas y escrituras remotas de pedidos (`order-service` vía Gateway).
abstract class OrderApi {
  /// Historial de pedidos del backend.
  Future<List<Order>> fetchOrders();

  /// Crea el pedido.
  ///
  /// [idempotencyKey] viaja en la cabecera `Idempotency-Key`: un reintento con
  /// la misma clave devuelve el pedido ya creado (`200`) sin duplicarlo.
  Future<Order> createOrder(
    CreateOrderCommand command, {
    required String idempotencyKey,
  });
}

/// Implementación sobre un [Dio] inyectado.
class DioOrderApi implements OrderApi {
  DioOrderApi(this._dio);

  final Dio _dio;

  /// Ruta de pedidos en el Gateway.
  static const ordersPath = '/api/orders';

  /// Cabecera de idempotencia del contrato de pedidos.
  static const idempotencyHeader = 'Idempotency-Key';

  @override
  Future<List<Order>> fetchOrders() async {
    try {
      final response = await _dio.get<Object?>(ordersPath);
      final data = response.data;
      if (data is! List) {
        throw const ServerException(
          message: 'El historial de pedidos llegó en un formato inesperado.',
        );
      }
      return [
        for (final item in data)
          if (item is Map) Order.fromJson(Map<String, dynamic>.from(item)),
      ];
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  @override
  Future<Order> createOrder(
    CreateOrderCommand command, {
    required String idempotencyKey,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        ordersPath,
        data: command.toJson(),
        options: Options(headers: {idempotencyHeader: idempotencyKey}),
      );
      final data = response.data;
      if (data is! Map) {
        throw const ServerException(
          message: 'El pedido creado llegó en un formato inesperado.',
        );
      }
      final json = Map<String, dynamic>.from(data);
      if (json['id'] == null) {
        throw const ServerException(
          message: 'El pedido creado llegó sin identificador.',
        );
      }
      return Order.fromJson(json);
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }
}
