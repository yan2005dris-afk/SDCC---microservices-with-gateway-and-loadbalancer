/// Lectores tolerantes para JSON del backend y filas de SQLite.
///
/// El backend serializa importes como entero o decimal y fechas como texto
/// ISO-8601; SQLite devuelve `int`, `double`, `String` o `null` en la misma
/// columna según el valor. Estos helpers normalizan esos casos sin lanzar.
library;

/// Convierte [value] a entero; [fallback] si no es un número válido.
int asInt(Object? value, {int fallback = 0}) => asIntOrNull(value) ?? fallback;

/// Convierte [value] a entero, o `null` si está ausente o no es numérico.
int? asIntOrNull(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) {
    final text = value.trim();
    return int.tryParse(text) ?? double.tryParse(text)?.toInt();
  }
  return null;
}

/// Convierte [value] a decimal; [fallback] si no es un número válido.
double asDouble(Object? value, {double fallback = 0}) =>
    asDoubleOrNull(value) ?? fallback;

/// Convierte [value] a decimal, o `null` si está ausente o no es numérico.
double? asDoubleOrNull(Object? value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value.trim());
  return null;
}

/// Interpreta banderas que llegan como `bool`, `0/1` o `"true"/"false"`.
bool asBool(Object? value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    switch (value.trim().toLowerCase()) {
      case 'true':
      case '1':
        return true;
      case 'false':
      case '0':
        return false;
    }
  }
  return fallback;
}

/// Interpreta una fecha ISO-8601 y la normaliza a UTC.
///
/// Devuelve `null` si [value] está vacío o no es una fecha reconocible: una
/// fecha inválida no debe tumbar la carga de la caché.
DateTime? asDateTime(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    final text = value.trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text)?.toUtc();
  }
  return null;
}

/// Serializa una fecha como texto ISO-8601 UTC (formato de las columnas
/// `TEXT` del esquema local), o `null` si no hay fecha.
String? dateTimeToText(DateTime? value) => value?.toUtc().toIso8601String();
