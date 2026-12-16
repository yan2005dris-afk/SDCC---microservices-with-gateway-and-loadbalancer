import 'dart:io';

import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';

/// Convierte los errores de dio en [AppException] con mensajes accionables.
///
/// Uso recomendado en repositorios:
///
/// ```dart
/// try {
///   final response = await dio.get('/api/products');
///   ...
/// } on DioException catch (error) {
///   throw mapDioException(error);
/// }
/// ```
AppException mapDioException(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const NetworkException(
        'La conexión tardó demasiado. Revisa tu red e inténtalo de nuevo.',
      );
    case DioExceptionType.connectionError:
      return const NetworkException();
    case DioExceptionType.badCertificate:
      return const NetworkException(
        'No se pudo verificar el certificado del servidor. '
        'Contacta al administrador.',
      );
    case DioExceptionType.cancel:
      return const NetworkException(
        'La solicitud se canceló. Inténtalo de nuevo.',
      );
    case DioExceptionType.badResponse:
      final response = error.response;
      final statusCode = response?.statusCode;
      if (statusCode == null) {
        return const NetworkException();
      }
      return mapHttpStatus(statusCode, responseBody: response?.data);
    case DioExceptionType.unknown:
      if (error.error is SocketException) {
        return const NetworkException();
      }
      return const NetworkException(
        'No se pudo completar la solicitud. '
        'Revisa tu conexión e inténtalo de nuevo.',
      );
  }
}
