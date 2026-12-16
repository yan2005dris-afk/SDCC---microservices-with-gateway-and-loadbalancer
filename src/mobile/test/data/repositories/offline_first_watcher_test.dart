import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/offline_first_watcher.dart';

import '../local/dao_test_utils.dart';

/// Pruebas del núcleo de lectura offline-first: observación de la caché local,
/// coalescencia de avisos y recuperación ante errores de lectura.
void main() {
  late DatabaseChanges changes;
  late StreamController<DataSource> sourceChanges;
  late int reads;
  late int value;
  late int starts;
  Object? readError;
  Completer<void>? readGate;

  setUp(() {
    changes = DatabaseChanges();
    sourceChanges = StreamController<DataSource>.broadcast();
    reads = 0;
    value = 0;
    starts = 0;
    readError = null;
    readGate = null;
  });

  tearDown(() async {
    await changes.dispose();
    await sourceChanges.close();
  });

  OfflineFirstWatcher<int> buildWatcher() => OfflineFirstWatcher<int>(
    notifier: changes,
    watchedTables: const {'products'},
    sourceStream: sourceChanges.stream,
    onStart: () async => starts++,
    reader: () async {
      reads++;
      final gate = readGate;
      if (gate != null) {
        readGate = null;
        await gate.future;
      }
      final error = readError;
      if (error != null) {
        readError = null;
        throw error;
      }
      return value;
    },
  );

  test('emite la lectura inicial y reemite solo por tablas observadas',
      () async {
    final collector = StreamCollector(buildWatcher().watch());
    addTearDown(collector.cancel);
    await waitUntil(() => collector.values.isNotEmpty);
    expect(collector.values, [0]);
    expect(starts, 1);

    // Una tabla que no se observa no provoca relectura.
    changes.notify({'orders'});
    await pumpEventQueue();
    expect(reads, 1);

    value = 1;
    changes.notify({'products'});
    await waitUntil(() => collector.values.length == 2);
    expect(collector.values.last, 1);
  });

  test('un cambio del origen de datos también relee', () async {
    final collector = StreamCollector(buildWatcher().watch());
    addTearDown(collector.cancel);
    await waitUntil(() => collector.values.isNotEmpty);

    value = 5;
    sourceChanges.add(DataSource.remote);
    await waitUntil(() => collector.values.length == 2);

    expect(collector.values.last, 5);
  });

  test('coalesce varios avisos durante una lectura en una sola relectura',
      () async {
    final collector = StreamCollector(buildWatcher().watch());
    addTearDown(collector.cancel);
    await waitUntil(() => collector.values.isNotEmpty);
    expect(reads, 1);

    final gate = Completer<void>();
    readGate = gate;
    changes.notify({'products'}); // lectura bloqueada
    await pumpEventQueue();
    changes.notify({'products'}); // llegan mientras lee: se coalescen
    changes.notify({'products'});
    expect(reads, 2);

    gate.complete();
    await waitUntil(() => reads == 3 && collector.values.length == 3);
  });

  test('un error de lectura se emite sin cerrar el stream y se recupera',
      () async {
    final collector = StreamCollector(buildWatcher().watch());
    addTearDown(collector.cancel);
    await waitUntil(() => collector.values.isNotEmpty);

    final gate = Completer<void>();
    readGate = gate;
    readError = StateError('fallo de lectura');
    changes.notify({'products'}); // lectura bloqueada que va a fallar
    await pumpEventQueue();
    changes.notify({'products'}); // aviso pendiente durante la lectura

    value = 7;
    gate.complete();
    await waitUntil(
      () => collector.errors.isNotEmpty && collector.values.last == 7,
    );
    expect(collector.errors.single, isA<StateError>());
  });

  test('al cancelar deja de leer aunque lleguen avisos', () async {
    final collector = StreamCollector(buildWatcher().watch());
    await waitUntil(() => collector.values.isNotEmpty);
    await collector.cancel();
    final afterCancel = reads;

    changes.notify({'products'});
    sourceChanges.add(DataSource.remote);
    await pumpEventQueue();

    expect(reads, afterCancel);
  });
}
