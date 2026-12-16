/// Formatos compartidos por las pantallas del catálogo.
library;

/// Precio con dos decimales, por ejemplo `$ 1899.99`.
String formatPrice(double value) => '\$ ${value.toStringAsFixed(2)}';

/// Fecha local legible (`dd/MM/yyyy HH:mm`), o [empty] si no hay fecha.
String formatTimestamp(DateTime? value, {String empty = 'nunca'}) {
  if (value == null) return empty;
  final local = value.toLocal();
  final date =
      '${_twoDigits(local.day)}/${_twoDigits(local.month)}/${local.year}';
  final time = '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
  return '$date $time';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
