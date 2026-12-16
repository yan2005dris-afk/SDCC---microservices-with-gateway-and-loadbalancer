import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/db/app_database.dart';
import 'package:sdcc_mobile/core/error/app_exception.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/saga_dao.dart';
import 'package:sdcc_mobile/data/local/sync_metadata_dao.dart';
import 'package:sdcc_mobile/data/models/saga.dart';
import 'package:sdcc_mobile/data/remote/saga_api.dart';
import 'package:sdcc_mobile/data/repositories/data_source.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository.dart';
import 'package:sdcc_mobile/data/repositories/saga_repository_impl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../local/dao_test_utils.dart';

/// Remoto falso de Sagas.
class _FakeSagaApi implements SagaApi {
  Saga? response;
  Object? error;
  Completer<void>? gate;
  final List<String> requested = [];

  @override
  Future<Saga> fetchSaga(String orderNumber) async {
    requested.add(orderNumber);
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    final failure = error;
    if (failure != null) throw failure;
    return response!;
  }
}

void main() {
  setUpAll(sqfliteFfiInit);

  final cachedSaga = Saga(
    orderNumber: 'ORD-101',
    status: 'PAYMENT_AUTHORIZED',
    currentStep: 'PAYMENT',
    correlationId: 'corr-1',
    terminal: false,
    updatedAt: DateTime.utc(2026, 1, 2, 10),
  );
  final completedSaga = Saga(
    orderNumber: 'ORD-101',
    status: 'COMPLETED',
    currentStep: 'COMPLETED',
    correlationId: 'corr-1',
    terminal: true,
    updatedAt: DateTime.utc(2026, 1, 2, 11),
  );

  late AppDatabase appDatabase;
  late DatabaseChanges changes;
  late SagaDao sagaDao;
  late SyncMetadataDao syncMetadataDao;
  late _FakeSagaApi remote;
  late SagaRepositoryImpl repository;
  StreamCollector<SagaState>? collector;

  setUp(() async {
    appDatabase = await openInMemoryDatabase();
    changes = DatabaseChanges();
    sagaDao = SagaDao(await appDatabase.database, changes: changes);
    syncMetadataDao = SyncMetadataDao(
      await appDatabase.database,
      changes: changes,
    );
    remote = _FakeSagaApi();
    repository = SagaRepositoryImpl(
      sagas: sagaDao,
      syncMetadata: syncMetadataDao,
      remoteApi: remote,
      remoteTimeout: const Duration(milliseconds: 100),
    );
  });

  tearDown(() async {
    await collector?.cancel();
    collector = null;
    await repository.dispose();
    await changes.dispose();
    await appDatabase.close();
  });

  test(
    'emite la Saga cacheada con su línea de tiempo antes del remoto',
    () async {
      await sagaDao.upsert(cachedSaga);
      remote
        ..gate = Completer<void>()
        ..response = completedSaga;

      collector = StreamCollector(repository.watchSaga('ORD-101'));
      await waitUntil(() => collector!.values.isNotEmpty);

      final first = collector!.values.first;
      expect(first.saga?.status, 'PAYMENT_AUTHORIZED');
      expect(first.source, DataSource.cache);
      expect(first.lastUpdatedAt, cachedSaga.updatedAt);
      expect(first.timeline, isNotEmpty);
      expect(
        first.timeline.take(3).map((e) => e.phase),
        everyElement(SagaTimelinePhase.completed),
      );
      expect(first.timeline[3].phase, SagaTimelinePhase.current);
      expect(first.timeline.last.phase, SagaTimelinePhase.pending);
    },
  );

  test('el refresco remoto actualiza la Saga y marca source remote', () async {
    await sagaDao.upsert(cachedSaga);
    remote.response = completedSaga;

    collector = StreamCollector(repository.watchSaga('ORD-101'));
    await waitUntil(
      () => collector!.values.any((s) => s.source == DataSource.remote),
    );

    final last = collector!.values.last;
    expect(last.saga?.status, 'COMPLETED');
    expect(last.source, DataSource.remote);
    expect(last.lastUpdatedAt, completedSaga.updatedAt);
    expect(
      last.timeline.map((e) => e.phase),
      everyElement(SagaTimelinePhase.completed),
    );
    expect((await sagaDao.findByOrderNumber('ORD-101'))?.status, 'COMPLETED');
  });

  test('si el remoto falla conserva la Saga cacheada', () async {
    await sagaDao.upsert(cachedSaga);
    remote.error = const NetworkException();

    collector = StreamCollector(repository.watchSaga('ORD-101'));
    await waitUntil(() => collector!.values.isNotEmpty);
    await repository.refresh('ORD-101');
    await pumpEventQueue();

    expect(collector!.values.last.saga?.status, 'PAYMENT_AUTHORIZED');
    expect(collector!.values.last.source, DataSource.cache);
    expect(remote.requested, contains('ORD-101'));
  });

  test('sin Saga cacheada ni remota emite estado vacío', () async {
    remote.error = const RejectedException('No encontrada', statusCode: 404);

    collector = StreamCollector(repository.watchSaga('ORD-404'));
    await waitUntil(() => collector!.values.isNotEmpty);
    await repository.refresh('ORD-404');
    await pumpEventQueue();

    expect(collector!.values.last.saga, isNull);
    expect(collector!.values.last.timeline, isEmpty);
    expect(collector!.values.last.source, DataSource.cache);
  });

  group('SagaTimeline', () {
    test('sin estado no hay hitos', () {
      expect(SagaTimeline.from(null), isEmpty);
    });

    test('una Saga compensada termina en un hito fallido', () {
      final timeline = SagaTimeline.from(
        Saga(orderNumber: 'ORD-9', status: 'COMPENSATED', terminal: true),
      );

      expect(timeline.last.status, 'COMPENSATED');
      expect(timeline.last.phase, SagaTimelinePhase.failed);
    });
  });
}
