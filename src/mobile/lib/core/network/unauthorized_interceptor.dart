import 'dart:async';

import 'package:dio/dio.dart';

/// Puente entre la capa de red y la de sesión.
///
/// El interceptor de 401 no conoce al `AuthController` (crearía una
/// dependencia circular con dio): solo publica que la sesión dejó de ser
/// válida y quien escuche decide limpiar la sesión y los datos locales.
class SessionExpiryNotifier {
  final StreamController<void> _controller = StreamController<void>.broadcast();

  /// Evento por cada 401 de una petición autenticada.
  Stream<void> get events => _controller.stream;

  /// Avisa de que el backend rechazó la sesión actual.
  void notifyExpired() {
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  Future<void> dispose() => _controller.close();
}

/// Fuerza el cierre de sesión cuando el backend responde 401.
///
/// La app trabaja offline-first: un 401 significa que el token guardado ya no
/// sirve, así que se avisa (sin esperar) para borrar sesión y datos locales.
class UnauthorizedInterceptor extends Interceptor {
  UnauthorizedInterceptor({required this.onUnauthorized});

  /// Rutas cuyo 401 no implica una sesión inválida.
  ///
  /// `POST /api/auth/login` responde 401 ante credenciales incorrectas: eso es
  /// un error del formulario, no un motivo para cerrar la sesión.
  static const ignoredPaths = <String>{'/api/auth/login'};

  /// Se invoca ante un 401 de una petición con sesión.
  final void Function() onUnauthorized;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final statusCode = err.response?.statusCode;
    if (statusCode == 401 && !ignoredPaths.contains(err.requestOptions.path)) {
      onUnauthorized();
    }
    handler.next(err);
  }
}
