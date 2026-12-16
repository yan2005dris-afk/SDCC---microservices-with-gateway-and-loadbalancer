import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Abre una base en memoria con el esquema v1 ya creado.
///
/// Requiere `sqfliteFfiInit()` en `setUpAll`.
Future<AppDatabase> openInMemoryDatabase() async {
  final appDatabase = AppDatabase(
    factory: databaseFactoryFfi,
    databasePath: inMemoryDatabasePath,
  );
  await appDatabase.database;
  return appDatabase;
}

/// Abre (o reabre) una base en disco dentro de [directory].
Future<AppDatabase> openTemporaryDatabase(Directory directory) async {
  final appDatabase = AppDatabase(
    factory: databaseFactoryFfi,
    databasePath: p.join(directory.path, 'sdcc_mobile_test.db'),
  );
  await appDatabase.database;
  return appDatabase;
}

/// Espera hasta que [condition] se cumpla; falla el test si no ocurre.
Future<void> waitUntil(bool Function() condition, {int times = 200}) async {
  for (var i = 0; i < times && !condition(); i++) {
    await pumpEventQueue(times: 1);
  }
  expect(condition(), isTrue, reason: 'La condición no se cumplió a tiempo');
}

/// Recoge los valores (y errores) de un stream para poder inspeccionarlos.
class StreamCollector<T> {
  StreamCollector(Stream<T> stream) {
    _subscription = stream.listen(
      values.add,
      onError: (Object error) => errors.add(error),
    );
  }

  final List<T> values = [];
  final List<Object> errors = [];
  late final StreamSubscription<T> _subscription;

  Future<void> cancel() => _subscription.cancel();
}
