import 'dart:async';

import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';

/// Observa la caché local y reemite el estado cuando cambian sus tablas o el
/// origen del último refresco.
///
/// Las lecturas se serializan y se coalescen: si llegan varios avisos durante
/// una lectura se hace una sola lectura extra con el último estado. Un error
/// de lectura se emite como error del stream sin cerrarlo.
class OfflineFirstWatcher<T> {
  OfflineFirstWatcher({
    required DatabaseChanges notifier,
    required Set<String> watchedTables,
    required Stream<DataSource> sourceStream,
    required Future<T> Function() reader,
    Future<void> Function()? onStart,
  }) : _changes = notifier,
       _tables = watchedTables,
       _sourceChanges = sourceStream,
       _read = reader,
       _onListen = onStart;

  final DatabaseChanges _changes;
  final Set<String> _tables;
  final Stream<DataSource> _sourceChanges;
  final Future<T> Function() _read;

  /// Se ejecuta al escuchar (por ejemplo, para lanzar el refresco remoto).
  final Future<void> Function()? _onListen;

  /// Stream de estados; se suscribe bajo demanda y se cancela al cancelar.
  Stream<T> watch() {
    late final StreamController<T> controller;
    StreamSubscription<void>? changesSubscription;
    StreamSubscription<DataSource>? sourceSubscription;
    var active = true;
    var reading = false;
    var dirty = false;

    Future<void> emit() async {
      if (reading) {
        dirty = true;
        return;
      }
      reading = true;
      try {
        var keepGoing = true;
        while (keepGoing && active) {
          dirty = false;
          final value = await _read();
          if (active) controller.add(value);
          keepGoing = dirty;
        }
      } catch (error, stackTrace) {
        if (active) controller.addError(error, stackTrace);
      } finally {
        reading = false;
      }
      // Un aviso pudo llegar entre la última comprobación y el fin de la
      // lectura: se atiende sin perder el último estado.
      if (dirty && active) unawaited(emit());
    }

    controller = StreamController<T>(
      onListen: () {
        changesSubscription = _changes
            .watch(_tables)
            .listen((_) => unawaited(emit()));
        sourceSubscription = _sourceChanges.listen((_) => unawaited(emit()));
        unawaited(emit());
        final start = _onListen;
        if (start != null) unawaited(start());
      },
      onCancel: () async {
        active = false;
        await changesSubscription?.cancel();
        await sourceSubscription?.cancel();
      },
    );
    return controller.stream;
  }
}
