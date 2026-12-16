import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// Destino de los logs; inyectable para probar sin consola.
typedef LogWriter = void Function(String message);

/// Logging de peticiones HTTP que nunca imprime credenciales.
///
/// Reglas:
/// - No se registran cuerpos de petición ni de respuesta (pueden contener el
///   token del login, contraseñas o datos personales).
/// - Las cabeceras sensibles (`Authorization`, cookies, API keys) y los
///   parámetros de query sensibles se sustituyen por `***`.
class SafeLogInterceptor extends Interceptor {
  SafeLogInterceptor({LogWriter? writer, bool? enabled})
      : _writer = writer ?? debugPrint,
        _enabled = enabled ?? !kReleaseMode;

  /// Texto con el que se sustituyen los valores sensibles.
  static const redacted = '***';

  static const _sensitiveHeaders = {
    'authorization',
    'cookie',
    'set-cookie',
    'proxy-authorization',
    'x-api-key',
  };

  static const _sensitiveQueryKeys = {
    'token',
    'access_token',
    'refresh_token',
    'password',
    'api_key',
    'apikey',
  };

  final LogWriter _writer;
  final bool _enabled;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (_enabled) {
      _writer('→ ${options.method} ${redactUri(options.uri)}');
      _logHeaders(options.headers);
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (_enabled) {
      final request = response.requestOptions;
      _writer(
        '← ${response.statusCode} ${request.method} ${redactUri(request.uri)}',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (_enabled) {
      final request = err.requestOptions;
      _writer(
        '✕ ${err.response?.statusCode ?? err.type.name} '
        '${request.method} ${redactUri(request.uri)}',
      );
      _logHeaders(request.headers);
      final responseHeaders = err.response?.headers.map;
      if (responseHeaders != null) {
        _logHeaders(responseHeaders);
      }
    }
    handler.next(err);
  }

  void _logHeaders(Map<String, dynamic> headers) {
    if (headers.isEmpty) return;
    final safe = headers.entries
        .map(
          (entry) => '${entry.key}: '
              '${_isSensitiveKey(entry.key) ? redacted : entry.value}',
        )
        .join(', ');
    _writer('  headers: $safe');
  }

  static bool _isSensitiveKey(String key) {
    final normalized = key.toLowerCase();
    return _sensitiveHeaders.contains(normalized) ||
        _sensitiveQueryKeys.contains(normalized);
  }

  /// Oculta los valores sensibles de la query string de [uri].
  ///
  /// Se reemplaza el par `clave=valor` sobre la query cruda (en vez de
  /// reconstruirla con [Uri.replace]) para que el resto se registre tal cual.
  static Uri redactUri(Uri uri) {
    final rawQuery = uri.query;
    if (rawQuery.isEmpty) return uri;
    final redactedQuery = rawQuery.split('&').map((pair) {
      final separator = pair.indexOf('=');
      if (separator <= 0) return pair;
      final key = Uri.decodeQueryComponent(pair.substring(0, separator));
      if (!_sensitiveQueryKeys.contains(key.toLowerCase())) return pair;
      return '${pair.substring(0, separator)}=$redacted';
    }).join('&');
    return uri.replace(query: redactedQuery);
  }
}
