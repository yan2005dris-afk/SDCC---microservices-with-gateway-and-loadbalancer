import 'package:dio/dio.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';

/// Alimenta la señal pasiva de conectividad con el tráfico real de la app.
///
/// - Cualquier respuesta del backend (incluidos 4xx) prueba que es alcanzable.
/// - Errores de conexión, timeouts o 5xx se informan como posible caída; el
///   servicio de conectividad lo confirma con un probe antes de cambiar.
///
/// Solo observa: nunca modifica ni bloquea la petición.
class ReachabilityInterceptor extends Interceptor {
  ReachabilityInterceptor({required this._signal});

  final ReachabilitySignal _signal;

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _signal.reportReachable();
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final status = err.response?.statusCode;
    if (status != null && status < 500) {
      _signal.reportReachable();
    } else if (status != null || _isTransportError(err.type)) {
      _signal.reportUnreachable();
    }
    handler.next(err);
  }

  static bool _isTransportError(DioExceptionType type) => switch (type) {
    DioExceptionType.connectionError ||
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => true,
    _ => false,
  };
}
