import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/data/models/order.dart';
import 'package:sdcc_mobile/data/models/order_item.dart';
import 'package:sdcc_mobile/data/models/pending_operation.dart';
import 'package:sdcc_mobile/data/models/product.dart';
import 'package:sdcc_mobile/data/models/saga.dart';

void main() {
  group('Product', () {
    test('fromJson lee la respuesta de inventario', () {
      final product = Product.fromJson({
        'id': 1,
        'productCode': 'PROD-001',
        'name': 'Laptop Pro 16',
        'description': 'Laptop de 16 pulgadas',
        'stock': 18,
        'reservedStock': 2,
        'unitPrice': 49.99,
        'updatedAt': '2026-01-01T10:05:00Z',
      });

      expect(product.productCode, 'PROD-001');
      expect(product.name, 'Laptop Pro 16');
      expect(product.description, 'Laptop de 16 pulgadas');
      expect(product.stock, 18);
      expect(product.unitPrice, 49.99);
    });

    test('fromJson tolera números como texto y decimales enteros', () {
      final product = Product.fromJson({
        'productCode': 'SKU-1',
        'name': 'Teclado',
        'stock': '7',
        'unitPrice': 10,
      });

      expect(product.stock, 7);
      expect(product.unitPrice, 10.0);
      expect(product.description, isNull);
    });

    test('toMap/fromRow hacen round-trip con la tabla products', () {
      const original = Product(
        productCode: 'SKU-1',
        name: 'Teclado',
        description: null,
        stock: 3,
        unitPrice: 12.5,
      );

      final row = original.toMap();
      expect(
        row.keys,
        containsAll(['product_code', 'name', 'stock', 'unit_price']),
      );

      final restored = Product.fromRow(row);
      expect(restored.productCode, original.productCode);
      expect(restored.name, original.name);
      expect(restored.stock, original.stock);
      expect(restored.unitPrice, original.unitPrice);
    });
  });

  group('OrderItem', () {
    test('fromJson asigna el pedido dueño y lee la línea', () {
      final item = OrderItem.fromJson({
        'id': 7,
        'productCode': 'PROD-001',
        'productName': 'Laptop',
        'quantity': 2,
        'unitPrice': 1899.99,
        'subtotal': 3799.98,
      }, orderId: 101);

      expect(item.id, 7);
      expect(item.orderId, 101);
      expect(item.quantity, 2);
      expect(item.subtotal, 3799.98);
    });

    test('toMap usa el orderId recibido y fromRow lo recupera', () {
      const item = OrderItem(
        id: 1,
        productCode: 'SKU-1',
        productName: 'Teclado',
        quantity: 1,
        unitPrice: 10,
        subtotal: 10,
      );

      final restored = OrderItem.fromRow(item.toMap(orderId: 42));
      expect(restored.orderId, 42);
      expect(restored.productCode, 'SKU-1');
      expect(restored.unitPrice, 10);
    });
  });

  group('Order', () {
    test('fromJson lee la respuesta 201 con líneas', () {
      final order = Order.fromJson({
        'id': 101,
        'orderNumber': 'ORD-1',
        'customerName': 'Juan Perez',
        'customerEmail': 'juan@example.invalid',
        'totalAmount': 3799.98,
        'status': 'CONFIRMED',
        'createdAt': '2026-11-18T16:00:00Z',
        'items': [
          {
            'id': 1,
            'productCode': 'PROD-001',
            'productName': 'Laptop Dell XPS 15',
            'quantity': 2,
            'unitPrice': 1899.99,
            'subtotal': 3799.98,
          },
        ],
      });

      expect(order.id, 101);
      expect(order.orderNumber, 'ORD-1');
      expect(order.totalAmount, 3799.98);
      expect(order.createdAt, DateTime.utc(2026, 11, 18, 16));
      expect(order.items, hasLength(1));
      expect(order.items.single.orderId, 101);
      expect(order.items.single.productCode, 'PROD-001');
    });

    test('fromJson acepta el listado aplanado del contrato', () {
      final order = Order.fromJson({
        'id': 101,
        'customerName': 'Juan Perez',
        'productCode': 'PROD-001',
        'quantity': 2,
        'totalPrice': 99.98,
        'status': 'CONFIRMED',
      });

      expect(order.orderNumber, isNull);
      expect(order.totalAmount, 99.98);
      expect(order.items, isEmpty);
      expect(order.createdAt, isNull);
    });

    test('toMap/fromRow conservan la cabecera y la fecha UTC', () {
      final order = Order(
        id: 5,
        orderNumber: 'ORD-5',
        customerName: 'Ana',
        status: 'PENDING',
        totalAmount: 20,
        createdAt: DateTime.parse('2026-01-02T03:04:05-05:00'),
      );

      final row = order.toMap();
      expect(row['created_at'], '2026-01-02T08:04:05.000Z');

      final restored = Order.fromRow(row);
      expect(restored.id, 5);
      expect(restored.orderNumber, 'ORD-5');
      expect(restored.createdAt, order.createdAt!.toUtc());
      expect(restored.items, isEmpty);
    });
  });

  group('Saga', () {
    test('fromJson lee la respuesta de la Saga', () {
      final saga = Saga.fromJson({
        'orderNumber': 'ORD-1',
        'status': 'COMPLETED',
        'currentStep': 'NOTIFY',
        'correlationId': 'corr-1',
        'failureReason': null,
        'terminal': true,
        'createdAt': '2026-11-18T16:00:00Z',
        'updatedAt': '2026-11-18T16:00:05Z',
      });

      expect(saga.orderNumber, 'ORD-1');
      expect(saga.terminal, isTrue);
      expect(saga.currentStep, 'NOTIFY');
      expect(saga.updatedAt, DateTime.utc(2026, 11, 18, 16, 0, 5));
    });

    test('toMap guarda terminal como 0/1 y fromRow lo interpreta', () {
      final saga = Saga(
        orderNumber: 'ORD-1',
        status: 'FAILED',
        failureReason: 'Pago rechazado',
        terminal: true,
        updatedAt: DateTime.utc(2026, 1, 1),
      );

      final row = saga.toMap();
      expect(row['terminal'], 1);

      final restored = Saga.fromRow(row);
      expect(restored.terminal, isTrue);
      expect(restored.failureReason, 'Pago rechazado');
    });
  });

  group('PendingOperation', () {
    test('fromRow aplica valores por defecto de la tabla', () {
      final operation = PendingOperation.fromRow({
        'id': 3,
        'type': 'createOrder',
        'payload': '{"productCode":"SKU-1","quantity":1}',
        'idempotency_key': 'key-1',
        'created_at': '2026-01-01T00:00:00Z',
        'attempts': 0,
        'last_error': null,
      });

      expect(operation.id, 3);
      expect(operation.attempts, 0);
      expect(operation.lastError, isNull);
      // Filas sin columnas v2 (o con valores desconocidos) quedan pendientes.
      expect(operation.status, PendingOperationStatus.pending);
      expect(operation.nextRetryAt, isNull);
      expect(operation.payloadJson, {'productCode': 'SKU-1', 'quantity': 1});
    });

    test('payloadJson devuelve null si el payload no es JSON', () {
      final operation = PendingOperation(
        type: 'createOrder',
        payload: 'esto no es json',
        idempotencyKey: 'key-1',
        createdAt: DateTime.utc(2026),
      );

      expect(operation.payloadJson, isNull);
    });

    test('toMap omite el id cuando aún no se insertó', () {
      final operation = PendingOperation(
        type: 'createOrder',
        payload: '{}',
        idempotencyKey: 'key-1',
        createdAt: DateTime.utc(2026),
      );

      expect(operation.toMap().containsKey('id'), isFalse);
      expect(operation.copyWith(id: 9).toMap()['id'], 9);
    });
  });
}
