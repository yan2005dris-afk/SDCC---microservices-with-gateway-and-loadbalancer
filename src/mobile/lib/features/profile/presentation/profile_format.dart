/// Formato de los datos del perfil, sin dependencias externas (no hay `intl`).
library;

/// Fecha y hora local de la última sincronización, o `Nunca` si no hay marca.
///
/// Se muestra en hora local porque es la que entiende el usuario; las marcas se
/// guardan en UTC.
String formatSyncTimestamp(DateTime? value) {
  if (value == null) return 'Nunca';
  final local = value.toLocal();
  String two(int number) => number.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

/// Etiqueta legible del número de operaciones pendientes.
String pendingOperationsLabel(int count) {
  if (count == 0) return 'Sin operaciones pendientes';
  if (count == 1) return '1 operación pendiente';
  return '$count operaciones pendientes';
}
