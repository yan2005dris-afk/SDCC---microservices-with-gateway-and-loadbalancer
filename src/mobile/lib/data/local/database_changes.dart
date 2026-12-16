import 'dart:async';

/// Notificador de cambios de las tablas locales para implementar `watch`.
///
/// sqflite no expone streams nativos: cada escritura hecha por un DAO avisa
/// aquí de las tablas afectadas y los streams creados con [watchQuery] vuelven
/// a consultar y emiten el resultado actualizado.
///
/// Es una notificación **en proceso**: escrituras hechas con SQL directo
/// (fuera de los DAOs) no despiertan a los observadores. Para la app es
/// suficiente porque todas las escrituras pasan por los DAOs; en tests se
/// puede inyectar una instancia propia.
class DatabaseChanges {
  DatabaseChanges();

  /// Instancia compartida por los DAOs de la app, para que un observador vea
  /// las escrituras hechas por cualquier otro DAO.
  static final DatabaseChanges shared = DatabaseChanges();

  final StreamController<Set<String>> _controller =
      StreamController<Set<String>>.broadcast(sync: true);
  bool _closed = false;

  /// Emite un evento cada vez que cambia alguna de [tables].
  Stream<void> watch(Set<String> tables) => _controller.stream
      .where((changed) => changed.any(tables.contains))
      .map((_) {});

  /// Avisa de que las filas de [tables] cambiaron.
  void notify(Iterable<String> tables) {
    if (_closed) return;
    _controller.add(tables.toSet());
  }

  /// Stream que emite [read] ahora y cada vez que cambian [tables].
  ///
  /// Las lecturas se serializan: si llegan varios cambios mientras una
  /// consulta está en curso se hace una sola lectura extra con el último
  /// estado. Los errores de [read] se emiten como error del stream sin
  /// cerrarlo.
  Stream<T> watchQuery<T>({
    required Set<String> tables,
    required Future<T> Function() read,
  }) {
    return Stream<T>.multi((controller) {
      var active = true;
      var reading = false;
      var dirty = false;
      late final StreamSubscription<void> subscription;

      Future<void> emit() async {
        if (reading) {
          dirty = true;
          return;
        }
        reading = true;
        try {
          var keepGoing = active;
          while (keepGoing) {
            dirty = false;
            try {
              final value = await read();
              if (active) controller.add(value);
            } catch (error, stackTrace) {
              if (active) controller.addError(error, stackTrace);
            }
            keepGoing = dirty && active;
          }
        } finally {
          reading = false;
        }
        // Un cambio pudo llegar entre la última comprobación y el cierre de
        // la lectura: se atiende sin perder el último estado.
        if (dirty && active) {
          await emit();
        }
      }

      subscription = watch(tables).listen((_) => unawaited(emit()));
      controller.onCancel = () {
        active = false;
        return subscription.cancel();
      };
      unawaited(emit());
    });
  }

  /// Cierra el notificador (útil en tests; la instancia compartida no se
  /// cierra en la app).
  Future<void> dispose() async {
    _closed = true;
    await _controller.close();
  }
}
