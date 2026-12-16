import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/features/auth/data/auth_api.dart';

import 'support/auth_fakes.dart';

/// Adaptador HTTP falso: responde sin red y registra las peticiones.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.responder);

  final FutureOr<ResponseBody> Function(RequestOptions options) responder;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return responder(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int statusCode, Object body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

({Dio dio, _FakeAdapter adapter}) _dioWith(
  FutureOr<ResponseBody> Function(RequestOptions options) responder,
) {
  final adapter = _FakeAdapter(responder);
  final dio = Dio(BaseOptions(baseUrl: 'http://test.local:8080'))
    ..httpClientAdapter = adapter;
  return (dio: dio, adapter: adapter);
}

void main() {
  group('login', () {
    test('envía las credenciales y parsea la sesión', () async {
      final expiresAt = DateTime.utc(2026, 12, 16, 20);
      final token = fakeJwt(expiresAt: expiresAt);
      final (:dio, :adapter) = _dioWith(
        (_) => _json(200, {
          'token': token,
          'expiresAt': expiresAt.toIso8601String(),
          'user': {
            'id': 1,
            'email': 'demo@sdcc.local',
            'displayName': 'Usuario Demo',
          },
        }),
      );

      final session = await HttpAuthApi(
        dio,
      ).login(email: ' demo@sdcc.local ', password: 'secreto');

      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.path, HttpAuthApi.loginPath);
      expect(request.data, {'email': 'demo@sdcc.local', 'password': 'secreto'});
      expect(session.token, token);
      expect(session.expiresAt, expiresAt);
      expect(session.user.displayName, 'Usuario Demo');
    });

    test('sin expiresAt usa el exp del JWT', () async {
      final expiresAt = DateTime.utc(2026, 12, 16, 20);
      final (:dio, adapter: _) = _dioWith(
        (_) => _json(200, {
          'token': fakeJwt(expiresAt: expiresAt),
          'user': {'id': 1, 'email': 'demo@sdcc.local'},
        }),
      );

      final session = await HttpAuthApi(
        dio,
      ).login(email: 'demo@sdcc.local', password: 'secreto');

      expect(
        session.expiresAt,
        DateTime.fromMillisecondsSinceEpoch(
          expiresAt.millisecondsSinceEpoch ~/ 1000 * 1000,
          isUtc: true,
        ),
      );
    });

    test('401 se traduce a credenciales incorrectas', () async {
      final (:dio, adapter: _) = _dioWith(
        (_) => _json(401, {'message': 'credenciales inválidas'}),
      );

      await expectLater(
        HttpAuthApi(dio).login(email: 'demo@sdcc.local', password: 'mala'),
        throwsA(
          isA<RejectedException>()
              .having((e) => e.statusCode, 'statusCode', 401)
              .having(
                (e) => e.message,
                'message',
                contains('Correo o contraseña incorrectos'),
              ),
        ),
      );
    });

    test('una respuesta sin token es un error de servidor', () async {
      final (:dio, adapter: _) = _dioWith((_) => _json(200, {'user': null}));

      await expectLater(
        HttpAuthApi(dio).login(email: 'demo@sdcc.local', password: 'secreto'),
        throwsA(isA<ServerException>()),
      );
    });

    test('5xx se traduce a ServerException', () async {
      final (:dio, adapter: _) = _dioWith(
        (_) => _json(503, {'error': 'caído'}),
      );

      await expectLater(
        HttpAuthApi(dio).login(email: 'demo@sdcc.local', password: 'secreto'),
        throwsA(isA<ServerException>()),
      );
    });
  });

  group('me y logout', () {
    test('me hace GET con la ruta del backend', () async {
      final (:dio, :adapter) = _dioWith(
        (_) => _json(200, {
          'id': 7,
          'email': 'demo@sdcc.local',
          'displayName': 'Demo',
        }),
      );

      final user = await HttpAuthApi(dio).me();

      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.path, HttpAuthApi.mePath);
      expect(user.id, '7');
      expect(user.displayName, 'Demo');
    });

    test('logout hace POST y acepta el 204', () async {
      final (:dio, :adapter) = _dioWith(
        (_) => ResponseBody.fromString('', 204),
      );

      await HttpAuthApi(dio).logout();

      expect(adapter.requests.single.method, 'POST');
      expect(adapter.requests.single.path, HttpAuthApi.logoutPath);
    });

    test('me con error del servidor se traduce a ServerException', () async {
      final (:dio, adapter: _) = _dioWith(
        (_) => _json(503, {'error': 'caído'}),
      );

      await expectLater(HttpAuthApi(dio).me(), throwsA(isA<ServerException>()));
    });

    test('logout sin red se traduce a NetworkException', () async {
      final (:dio, adapter: _) = _dioWith(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );

      await expectLater(
        HttpAuthApi(dio).logout(),
        throwsA(isA<NetworkException>()),
      );
    });
  });
}
