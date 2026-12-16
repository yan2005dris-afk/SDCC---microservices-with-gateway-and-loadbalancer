import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/network/error_mapper.dart';

DioException _dioError(
  DioExceptionType type, {
  Response<dynamic>? response,
  Object? error,
}) {
  return DioException(
    requestOptions: RequestOptions(path: '/api/orders'),
    type: type,
    response: response,
    error: error,
  );
}

Response<dynamic> _response(int statusCode, {Object? data}) {
  return Response(
    requestOptions: RequestOptions(path: '/api/orders'),
    statusCode: statusCode,
    data: data,
  );
}

void main() {
  group('mapDioException', () {
    test('timeout de conexión se traduce a NetworkException', () {
      expect(
        mapDioException(_dioError(DioExceptionType.connectionTimeout)),
        isA<NetworkException>(),
      );
    });

    test('timeout de recepción se traduce a NetworkException', () {
      expect(
        mapDioException(_dioError(DioExceptionType.receiveTimeout)),
        isA<NetworkException>(),
      );
    });

    test('error de conexión se traduce a NetworkException', () {
      expect(
        mapDioException(_dioError(DioExceptionType.connectionError)),
        isA<NetworkException>(),
      );
    });

    test('SocketException se traduce a NetworkException', () {
      final error = mapDioException(
        _dioError(
          DioExceptionType.unknown,
          error: const SocketException('sin ruta al host'),
        ),
      );
      expect(error, isA<NetworkException>());
    });

    test('401 se traduce a UnauthorizedException', () {
      final error = mapDioException(
        _dioError(
          DioExceptionType.badResponse,
          response: _response(401),
        ),
      );
      expect(error, isA<UnauthorizedException>());
    });

    test('500 se traduce a ServerException', () {
      final error = mapDioException(
        _dioError(
          DioExceptionType.badResponse,
          response: _response(500),
        ),
      );
      expect(error, isA<ServerException>());
      expect((error as ServerException).statusCode, 500);
    });

    test('4xx con mensaje del backend se traduce a RejectedException', () {
      final error = mapDioException(
        _dioError(
          DioExceptionType.badResponse,
          response: _response(
            409,
            data: {'message': 'Ya existe un pedido con esa clave'},
          ),
        ),
      );
      expect(error, isA<RejectedException>());
      expect(error.message, 'Ya existe un pedido con esa clave');
    });

    test('respuesta sin código HTTP se trata como NetworkException', () {
      final error = mapDioException(
        _dioError(DioExceptionType.badResponse),
      );
      expect(error, isA<NetworkException>());
    });

    test('cancelación y certificado inválido se tratan como red', () {
      expect(
        mapDioException(_dioError(DioExceptionType.cancel)),
        isA<NetworkException>(),
      );
      expect(
        mapDioException(_dioError(DioExceptionType.badCertificate)),
        isA<NetworkException>(),
      );
    });
  });
}
