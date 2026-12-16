import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';

/// Añade `Authorization: Bearer <token>` a cada petición si hay sesión.
///
/// Se registra antes que el interceptor de logging para que este vea la
/// cabecera (redactada) tal como sale a la red.
class TokenInterceptor extends Interceptor {
  TokenInterceptor({required this.tokenStore});

  static const headerName = 'Authorization';

  final TokenStore tokenStore;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await tokenStore.read();
    if (token != null && token.isNotEmpty) {
      options.headers[headerName] = 'Bearer $token';
    }
    handler.next(options);
  }
}
