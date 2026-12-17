import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/sync/pending_operation_handler.dart';

import 'pending_operation_types.dart';

/// Reenvía un pedido creado sin conexión (`POST /api/orders`).
///
/// Vive con los datos de pedidos: solo él conoce la forma del payload
/// `CREATE_ORDER`. Los metadatos locales (`checkoutId`) no se envían.
class CreateOrderHandler implements PendingOperationHandler {
  const CreateOrderHandler(this._orderApi);

  final OrderApi _orderApi;

  @override
  String get type => PendingOperationType.createOrder;

  @override
  Future<void> send(PendingOperation operation) async {
    final payload = operation.payloadJson;
    final productCode = payload?['productCode'];
    final quantity = payload?['quantity'];
    if (payload == null ||
        productCode is! String ||
        productCode.isEmpty ||
        quantity is! int ||
        quantity <= 0) {
      throw const InvalidPendingOperation(
        'La operación pendiente no tiene un pedido válido.',
      );
    }
    await _orderApi.createOrder(
      CreateOrderCommand(
        productCode: productCode,
        quantity: quantity,
        customerName: payload['customerName'] as String?,
        customerEmail: payload['customerEmail'] as String?,
      ),
      idempotencyKey: operation.idempotencyKey,
    );
  }
}
