import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/remote/order_api.dart';
import 'package:sdcc_mobile/data/remote/product_api.dart';
import 'package:sdcc_mobile/data/remote/saga_api.dart';

/// Adaptador de Dio que responde desde una función, sin red real.
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dioWith(_StubAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://test.local'))..httpClientAdapter = adapter;

ResponseBody _json(Object? data, {int statusCode = 200}) =>
    ResponseBody.fromString(
      jsonEncode(data),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

Map<String, dynamic> _productJson(String code, String name) => {
  'productCode': code,
  'name': name,
  'description': null,
  'stock': 3,
  'unitPrice': 9.5,
};

Map<String, dynamic> _orderJson({int id = 101}) => {
  'id': id,
  'orderNumber': 'ORD-$id',
  'customerName': 'Juan Perez',
  'customerEmail': 'juan@example.invalid',
  'totalAmount': 1899.99,
  'status': 'CONFIRMED',
  'createdAt': '2026-01-02T03:04:05Z',
  'items': [
    {
      'id': 1,
      'productCode': 'PROD-001',
      'productName': 'Laptop Pro 16',
      'quantity': 1,
      'unitPrice': 1899.99,
      'subtotal': 1899.99,
    },
  ],
};

void main() {
  group('DioProductApi', () {
    test('recorre las páginas del sobre paginado', () async {
      final adapter = _StubAdapter((options) async {
        final page = options.queryParameters['page'] as int;
        return _json({
          'content': [
            page == 0
                ? _productJson('PROD-001', 'Laptop')
                : _productJson('PROD-002', 'Teclado'),
          ],
          'totalPages': 2,
          'currentPage': page,
          'size': 100,
        });
      });
      final api = DioProductApi(_dioWith(adapter));

      final products = await api.fetchProducts();

      expect(products.map((p) => p.productCode), ['PROD-001', 'PROD-002']);
      expect(
        adapter.requests.map((r) => r.path),
        everyElement('/api/inventory'),
      );
      expect(adapter.requests.map((r) => r.queryParameters['page']), [0, 1]);
      expect(
        adapter.requests.map((r) => r.queryParameters['size']),
        everyElement(100),
      );
    });

    test('tolera una lista plana', () async {
      final adapter = _StubAdapter(
        (_) async => _json([_productJson('PROD-001', 'Laptop')]),
      );

      final products = await DioProductApi(_dioWith(adapter)).fetchProducts();

      expect(products.single.productCode, 'PROD-001');
    });

    test(
      'un formato inesperado no vacía la caché: lanza ServerException',
      () async {
        final adapter = _StubAdapter((_) async => _json({'foo': 'bar'}));

        expect(
          DioProductApi(_dioWith(adapter)).fetchProducts(),
          throwsA(isA<ServerException>()),
        );
      },
    );

    test('un 5xx se traduce a ServerException', () async {
      final adapter = _StubAdapter(
        (_) async => _json({'error': 'caído'}, statusCode: 503),
      );

      expect(
        DioProductApi(_dioWith(adapter)).fetchProducts(),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('DioOrderApi', () {
    test('crea el pedido con Idempotency-Key y parsea el 201', () async {
      final adapter = _StubAdapter(
        (_) async => _json(_orderJson(), statusCode: 201),
      );
      final api = DioOrderApi(_dioWith(adapter));

      final order = await api.createOrder(
        const CreateOrderCommand(productCode: 'PROD-001', quantity: 2),
        idempotencyKey: 'uuid-1234',
      );

      expect(order.id, 101);
      expect(order.orderNumber, 'ORD-101');
      expect(order.items.single.productCode, 'PROD-001');

      final request = adapter.requests.single;
      expect(request.path, '/api/orders');
      expect(request.method, 'POST');
      expect(request.headers['Idempotency-Key'], 'uuid-1234');
      final sent = request.data;
      final body = sent is String
          ? jsonDecode(sent) as Map<String, dynamic>
          : Map<String, dynamic>.from(sent as Map);
      expect(body, {'productCode': 'PROD-001', 'quantity': 2});
    });

    test('un 200 (replay idempotente) también devuelve el pedido', () async {
      final adapter = _StubAdapter(
        (_) async => _json(_orderJson(), statusCode: 200),
      );

      final order = await DioOrderApi(_dioWith(adapter)).createOrder(
        const CreateOrderCommand(productCode: 'PROD-001', quantity: 1),
        idempotencyKey: 'uuid-1234',
      );

      expect(order.id, 101);
    });

    test(
      'un 400 se traduce a RejectedException con el mensaje del backend',
      () async {
        final adapter = _StubAdapter(
          (_) async => _json({'error': 'Stock insuficiente'}, statusCode: 400),
        );

        expect(
          DioOrderApi(_dioWith(adapter)).createOrder(
            const CreateOrderCommand(productCode: 'PROD-001', quantity: 99),
            idempotencyKey: 'uuid-1234',
          ),
          throwsA(
            isA<RejectedException>()
                .having((e) => e.message, 'message', 'Stock insuficiente')
                .having((e) => e.statusCode, 'statusCode', 400),
          ),
        );
      },
    );

    test('un timeout de red se traduce a NetworkException', () async {
      final adapter = _StubAdapter(
        (options) async => throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );

      expect(
        DioOrderApi(_dioWith(adapter)).createOrder(
          const CreateOrderCommand(productCode: 'PROD-001', quantity: 1),
          idempotencyKey: 'uuid-1234',
        ),
        throwsA(isA<NetworkException>()),
      );
    });

    test('lista el historial de pedidos', () async {
      final adapter = _StubAdapter(
        (_) async => _json([_orderJson(), _orderJson(id: 102)]),
      );

      final orders = await DioOrderApi(_dioWith(adapter)).fetchOrders();

      expect(orders.map((o) => o.id), [101, 102]);
    });
  });

  group('DioSagaApi', () {
    test('consulta la Saga del pedido con la ruta codificada', () async {
      final adapter = _StubAdapter(
        (_) async => _json({
          'orderNumber': 'ORD 1/2',
          'status': 'COMPLETED',
          'currentStep': 'COMPLETED',
          'correlationId': 'corr-1',
          'failureReason': null,
          'terminal': true,
          'createdAt': '2026-01-02T03:00:00Z',
          'updatedAt': '2026-01-02T03:04:05Z',
        }),
      );

      final saga = await DioSagaApi(_dioWith(adapter)).fetchSaga('ORD 1/2');

      expect(saga.status, 'COMPLETED');
      expect(saga.terminal, isTrue);
      expect(adapter.requests.single.path, '/api/orders/ORD%201%2F2/saga');
    });

    test('un 404 se traduce a RejectedException', () async {
      final adapter = _StubAdapter(
        (_) async => _json({
          'type': 'about:blank',
          'title': 'Not Found',
          'status': 404,
          'detail': 'Saga no encontrada',
        }, statusCode: 404),
      );

      expect(
        DioSagaApi(_dioWith(adapter)).fetchSaga('ORD-404'),
        throwsA(
          isA<RejectedException>().having(
            (e) => e.message,
            'message',
            'Saga no encontrada',
          ),
        ),
      );
    });
  });
}
