/// Formatos de presentación de la feature de pedidos.
///
/// La app no depende de `intl` (no está en `pubspec.yaml`), así que el formato
/// de fecha y monto se resuelve aquí, en hora local del dispositivo.
library;

/// Fecha legible `dd/MM/yyyy HH:mm` en hora local, o `Sin fecha`.
String formatDateTime(DateTime? value) {
  if (value == null) return 'Sin fecha';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Monto con dos decimales, por ejemplo `$ 99.98`.
String formatAmount(double value) => '\$ ${value.toStringAsFixed(2)}';

/// Texto de cantidad de líneas: `1 artículo`, `3 artículos`.
String formatItemCount(int count) =>
    count == 1 ? '1 artículo' : '$count artículos';
