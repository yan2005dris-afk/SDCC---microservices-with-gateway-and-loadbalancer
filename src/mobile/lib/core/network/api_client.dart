import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/config/app_config.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/network/reachability_interceptor.dart';
import 'package:sdcc_mobile/core/network/safe_log_interceptor.dart';
import 'package:sdcc_mobile/core/network/token_interceptor.dart';
import 'package:sdcc_mobile/core/network/unauthorized_interceptor.dart';
import 'package:sdcc_mobile/core/storage/token_store.dart';

/// Timeout de conexión del cliente HTTP.
const apiConnectTimeout = Duration(seconds: 5);

/// Timeout de recepción (el `POST` de un pedido recorre toda la Saga).
const apiReceiveTimeout = Duration(seconds: 30);

/// Crea el cliente dio compartido de la app.
///
/// - Base URL desde [AppConfig.apiBaseUrl] (se puede sobreescribir en tests).
/// - Interceptor de token desde [TokenStore] y logging que redacta secretos.
/// - Si [onUnauthorized] se indica, un 401 de una petición con sesión lo invoca
///   (el login queda excluido: allí 401 son credenciales incorrectas).
/// - Si [reachability] se indica, cada respuesta o fallo alimenta la señal
///   pasiva de conectividad.
/// - Los errores se traducen con `mapDioException` en la capa de repositorios.
Dio createApiClient({
  required TokenStore tokenStore,
  String? baseUrl,
  LogWriter? logWriter,
  bool? enableLogging,
  void Function()? onUnauthorized,
  ReachabilitySignal? reachability,
}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl ?? AppConfig.apiBaseUrl,
      connectTimeout: apiConnectTimeout,
      receiveTimeout: apiReceiveTimeout,
      responseType: ResponseType.json,
    ),
  );
  dio.interceptors.addAll([
    TokenInterceptor(tokenStore: tokenStore),
    if (onUnauthorized != null)
      UnauthorizedInterceptor(onUnauthorized: onUnauthorized),
    if (reachability != null) ReachabilityInterceptor(signal: reachability),
    SafeLogInterceptor(writer: logWriter, enabled: enableLogging),
  ]);
  return dio;
}
