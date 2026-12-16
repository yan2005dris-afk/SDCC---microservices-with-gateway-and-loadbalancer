import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/network/safe_log_interceptor.dart';
import 'package:sdcc_mobile/core/network/token_interceptor.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';

class _FakeTokenStore implements TokenStore {
  _FakeTokenStore([this.token]);

  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> clear() async => token = null;
}

/// Adaptador HTTP falso: registra las peticiones y responde sin red.
class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter({this.statusCode = 200, this.body = '{"ok":true}'});

  final int statusCode;
  final String body;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dioWith(_RecordingAdapter adapter, List<Interceptor> interceptors) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost:8080'))
    ..httpClientAdapter = adapter;
  dio.interceptors.addAll(interceptors);
  return dio;
}

void main() {
  group('TokenInterceptor', () {
    test('añade Authorization cuando hay token guardado', () async {
      final adapter = _RecordingAdapter();
      final dio = _dioWith(adapter, [
        TokenInterceptor(tokenStore: _FakeTokenStore('token-secreto')),
      ]);

      await dio.get('/api/products');

      expect(
        adapter.requests.single.headers[TokenInterceptor.headerName],
        'Bearer token-secreto',
      );
    });

    test('no añade Authorization cuando no hay token', () async {
      final adapter = _RecordingAdapter();
      final dio = _dioWith(adapter, [
        TokenInterceptor(tokenStore: _FakeTokenStore()),
      ]);

      await dio.get('/api/products');

      expect(
        adapter.requests.single.headers.containsKey(
          TokenInterceptor.headerName,
        ),
        isFalse,
      );
    });

    test('lee el token en cada petición (login/logout en caliente)', () async {
      final adapter = _RecordingAdapter();
      final store = _FakeTokenStore('token-uno');
      final dio = _dioWith(adapter, [TokenInterceptor(tokenStore: store)]);

      await dio.get('/api/a');
      await store.write('token-dos');
      await dio.get('/api/b');

      expect(
        adapter.requests.map((r) => r.headers[TokenInterceptor.headerName]),
        ['Bearer token-uno', 'Bearer token-dos'],
      );
    });
  });

  group('SafeLogInterceptor', () {
    test('redacta Authorization y parámetros de query sensibles', () async {
      final logs = <String>[];
      final adapter = _RecordingAdapter();
      final dio = _dioWith(adapter, [
        TokenInterceptor(tokenStore: _FakeTokenStore('token-secreto')),
        SafeLogInterceptor(writer: logs.add, enabled: true),
      ]);

      await dio.get(
        '/api/orders',
        queryParameters: {'token': 'otro-secreto', 'page': 1},
      );

      final output = logs.join('\n');
      expect(output, contains('GET'));
      expect(output, contains('Authorization: ***'));
      expect(output, contains('token=***'));
      expect(output, contains('page=1'));
      expect(output, isNot(contains('token-secreto')));
      expect(output, isNot(contains('otro-secreto')));
    });

    test('en errores también redacta y nunca imprime cuerpos', () async {
      final logs = <String>[];
      final adapter = _RecordingAdapter(
        statusCode: 401,
        body: '{"message":"credenciales inválidas"}',
      );
      final dio = _dioWith(adapter, [
        TokenInterceptor(tokenStore: _FakeTokenStore('token-secreto')),
        SafeLogInterceptor(writer: logs.add, enabled: true),
      ]);

      await expectLater(
        dio.get('/api/private'),
        throwsA(isA<DioException>()),
      );

      final output = logs.join('\n');
      expect(output, contains('401'));
      expect(output, contains('Authorization: ***'));
      expect(output, isNot(contains('token-secreto')));
      expect(output, isNot(contains('credenciales inválidas')));
    });

    test('deshabilitado no escribe nada', () async {
      final logs = <String>[];
      final adapter = _RecordingAdapter();
      final dio = _dioWith(adapter, [
        SafeLogInterceptor(writer: logs.add, enabled: false),
      ]);

      await dio.get('/api/products');

      expect(logs, isEmpty);
    });
  });
}
