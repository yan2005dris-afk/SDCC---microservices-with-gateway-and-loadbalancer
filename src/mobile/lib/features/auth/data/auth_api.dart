import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/core/network/error_mapper.dart';

import '../domain/auth_session.dart';
import '../domain/auth_user.dart';

/// Contrato de comunicación con `auth-service`.
abstract interface class AuthApi {
  Future<AuthSession> login({required String email, required String password});

  Future<AuthUser> me();

  Future<void> logout();
}

/// Cliente HTTP de autenticación sobre [Dio].
class HttpAuthApi implements AuthApi {
  HttpAuthApi(this._dio);

  static const String loginPath = '/api/auth/login';
  static const String mePath = '/api/auth/me';
  static const String logoutPath = '/api/auth/logout';

  final Dio _dio;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        loginPath,
        data: {'email': email.trim(), 'password': password},
      );
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw const ServerException(
          message: 'Respuesta inválida del servidor.',
        );
      }
      return AuthSession.fromJson(data);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.badResponse &&
          error.response?.statusCode == 401) {
        throw const RejectedException(
          'Correo o contraseña incorrectos.',
          statusCode: 401,
        );
      }
      throw mapDioException(error);
    } on FormatException catch (error) {
      throw ServerException(message: error.message);
    }
  }

  @override
  Future<AuthUser> me() async {
    try {
      final response = await _dio.get<Object?>(mePath);
      final data = response.data;
      if (data is! Map<String, dynamic>) {
        throw const ServerException(
          message: 'Respuesta inválida del servidor.',
        );
      }
      return AuthUser.fromJson(data);
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }

  @override
  Future<void> logout() async {
    try {
      await _dio.post<void>(logoutPath);
    } on DioException catch (error) {
      throw mapDioException(error);
    }
  }
}
