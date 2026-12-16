/// Serializa los refrescos remotos de un repositorio.
///
/// Si ya hay un refresco en curso para la misma [key] se reutiliza su futuro,
/// de modo que dos pantallas abiertas a la vez no lanzan peticiones
/// duplicadas. Nunca propaga el error: un refresco fallido solo significa que
/// se conserva la caché y el estado queda marcado como [DataSource.cache].
class RefreshGuard {
  final Map<Object?, Future<bool>> _inFlight = {};

  /// Ejecuta [refresh] (una vez a la vez por [key]).
  ///
  /// Devuelve `true` si el refresco terminó bien y `false` si falló.
  Future<bool> run(Future<void> Function() refresh, {Object? key}) {
    final existing = _inFlight[key];
    if (existing != null) return existing;
    final future = _run(refresh, key);
    _inFlight[key] = future;
    return future;
  }

  Future<bool> _run(Future<void> Function() refresh, Object? key) async {
    try {
      await refresh();
      return true;
    } on Exception {
      // Sin red, timeout o error del servidor: la caché sigue siendo válida.
      return false;
    } finally {
      _inFlight.remove(key);
    }
  }
}
