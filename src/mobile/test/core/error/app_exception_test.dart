import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';

void main() {
  group('mapHttpStatus', () {
    test('401 se traduce a UnauthorizedException', () {
      expect(mapHttpStatus(401), isA<UnauthorizedException>());
    });

    test('5xx se traduce a ServerException con el código', () {
      final error = mapHttpStatus(503);
      expect(error, isA<ServerException>());
      expect((error as ServerException).statusCode, 503);
    });

    test('4xx de negocio se traduce a RejectedException con mensaje JSON', () {
      final error = mapHttpStatus(
        409,
        responseBody: '{"message": "Stock insuficiente para el producto"}',
      );
      expect(error, isA<RejectedException>());
      expect(error.message, 'Stock insuficiente para el producto');
      expect((error as RejectedException).statusCode, 409);
    });

    test('4xx acepta el cuerpo ya decodificado por dio', () {
      final error = mapHttpStatus(
        400,
        responseBody: {'error': 'La cantidad debe ser mayor que cero'},
      );
      expect(error, isA<RejectedException>());
      expect(error.message, 'La cantidad debe ser mayor que cero');
    });

    test('4xx sin mensaje usa un mensaje genérico accionable en español', () {
      final error = mapHttpStatus(404);
      expect(error, isA<RejectedException>());
      expect(error.message, contains('404'));
      expect(error.message, contains('inténtalo de nuevo'));
    });

    test('un cuerpo que no es JSON no rompe el mapeo', () {
      final error = mapHttpStatus(
        422,
        responseBody: '<html>Unprocessable</html>',
      );
      expect(error, isA<RejectedException>());
      expect(error.message, contains('422'));
    });

    test('recorta mensajes del backend demasiado largos', () {
      final longMessage = 'x' * 500;
      final error = mapHttpStatus(
        400,
        responseBody: '{"message": "$longMessage"}',
      );
      expect(error.message.length, lessThanOrEqualTo(303));
      expect(error.message, endsWith('...'));
    });

    test('un código no esperado no se queda sin excepción', () {
      expect(mapHttpStatus(302), isA<ServerException>());
    });
  });
}
