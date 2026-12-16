/// Origen del estado que emite un repositorio offline-first.
enum DataSource {
  /// Datos traídos del backend en el último refresco.
  remote,

  /// Datos servidos desde la caché local (SQLite).
  cache,
}
