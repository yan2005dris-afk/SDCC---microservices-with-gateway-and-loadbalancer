import 'package:sdcc_mobile/core/error/app_exception.dart';

/// Mensaje mostrable de un error de la feature de pedidos.
///
/// La capa de datos ya traduce sus fallos a [AppException] con texto en
/// español; cualquier otro error se resume con [fallback].
String orderErrorMessage(
  Object error, {
  String fallback = 'No se pudieron actualizar los datos. Inténtalo de nuevo.',
}) {
  if (error is AppException) return error.message;
  return fallback;
}
