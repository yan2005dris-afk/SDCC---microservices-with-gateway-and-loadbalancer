import 'dart:convert';

/// Error de dominio de la app.
///
/// Toda la capa de datos traduce sus fallos a una de las subclases para que la
/// presentación solo tenga que mostrar [message].
sealed class AppException implements Exception {
  const AppException(this.message);

  /// Mensaje en español, pensado para mostrarse al usuario.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Sin red, timeout o conexión interrumpida.
class NetworkException extends AppException {
  const NetworkException([
    super.message = 'No hay conexión. Revisa tu red e inténtalo de nuevo.',
  ]);
}

/// El servidor respondió con un error 5xx.
class ServerException extends AppException {
  const ServerException({
    this.statusCode,
    String message =
        'El servidor no está disponible. Inténtalo de nuevo en unos instantes.',
  }) : super(message);

  final int? statusCode;
}

/// La sesión no es válida o expiró (HTTP 401).
class UnauthorizedException extends AppException {
  const UnauthorizedException([
    super.message = 'Tu sesión expiró. Vuelve a iniciar sesión.',
  ]);
}

/// La solicitud fue rechazada por una regla de negocio (4xx distinto de 401).
class RejectedException extends AppException {
  const RejectedException(super.message, {this.statusCode});

  final int? statusCode;
}

/// Traduce un código HTTP a la excepción de dominio correspondiente.
///
/// [responseBody] puede ser el cuerpo ya decodificado por dio (`Map`) o el
/// texto crudo; si trae un mensaje del backend se usa para los 4xx.
AppException mapHttpStatus(int statusCode, {Object? responseBody}) {
  if (statusCode == 401) {
    return const UnauthorizedException();
  }
  if (statusCode >= 500) {
    return ServerException(statusCode: statusCode);
  }
  if (statusCode >= 400) {
    return RejectedException(
      _serverMessage(responseBody) ??
          'La solicitud no se pudo completar ($statusCode). '
              'Revisa los datos e inténtalo de nuevo.',
      statusCode: statusCode,
    );
  }
  return ServerException(
    statusCode: statusCode,
    message: 'Respuesta inesperada del servidor ($statusCode). '
        'Inténtalo de nuevo.',
  );
}

/// Extrae un mensaje legible del cuerpo de error del backend, si lo hay.
String? _serverMessage(Object? responseBody) {
  if (responseBody == null) return null;

  Object? decoded = responseBody;
  if (decoded is String) {
    final text = decoded.trim();
    if (text.isEmpty) return null;
    try {
      decoded = jsonDecode(text);
    } on FormatException {
      // El cuerpo no es JSON: se descarta y se usa el mensaje genérico.
      return null;
    }
  }

  if (decoded is Map) {
    for (final key in const ['message', 'error', 'detail']) {
      final value = decoded[key];
      if (value is String && value.trim().isNotEmpty) {
        final message = value.trim();
        return message.length > 300
            ? '${message.substring(0, 300)}...'
            : message;
      }
    }
  }
  return null;
}
