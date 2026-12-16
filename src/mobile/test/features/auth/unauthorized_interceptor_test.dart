import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/network/unauthorized_interceptor.dart';

/// Adaptador HTTP falso que siempre responde 401.
class _UnauthorizedAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"message":"no autorizado"}',
      401,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _UnauthorizedAdapter adapter;
  late int unauthorizedCalls;
  late Dio dio;

  setUp(() {
    adapter = _UnauthorizedAdapter();
    unauthorizedCalls = 0;
    dio = Dio(BaseOptions(baseUrl: 'http://test.local:8080'))
      ..httpClientAdapter = adapter
      ..interceptors.add(
        UnauthorizedInterceptor(onUnauthorized: () => unauthorizedCalls++),
      );
  });

  test('un 401 de una petición con sesión avisa', () async {
    await expectLater(dio.get('/api/orders'), throwsA(isA<DioException>()));

    expect(unauthorizedCalls, 1);
  });

  test('el 401 del login no cierra la sesión', () async {
    await expectLater(
      dio.post('/api/auth/login', data: {'email': 'a', 'password': 'b'}),
      throwsA(isA<DioException>()),
    );

    expect(adapter.requests.single.path, '/api/auth/login');
    expect(unauthorizedCalls, 0);
  });

  test('otros errores no avisan', () async {
    dio.httpClientAdapter = _FixedStatusAdapter(500);

    await expectLater(dio.get('/api/orders'), throwsA(isA<DioException>()));

    expect(unauthorizedCalls, 0);
  });
}

class _FixedStatusAdapter implements HttpClientAdapter {
  _FixedStatusAdapter(this.statusCode);

  final int statusCode;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString('', statusCode);
  }

  @override
  void close({bool force = false}) {}
}
