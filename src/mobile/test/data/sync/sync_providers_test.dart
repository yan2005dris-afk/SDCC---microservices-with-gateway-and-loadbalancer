import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/data/sync/sync_providers.dart';
import 'package:sdcc_mobile/data/sync/sync_service.dart';
import 'package:sdcc_mobile/data/sync/sync_status.dart';

import '../local/dao_test_utils.dart';

/// Sincronizador falso: fija el estado actual y emite los cambios del test.
class _FakeSync implements PendingSync {
  _FakeSync(this.currentStatus);

  @override
  SyncStatus currentStatus;

  final _controller = StreamController<SyncStatus>.broadcast();

  @override
  Stream<SyncStatus> get status => _controller.stream;

  @override
  Future<void> syncNow({bool retryFailed = true}) async {}

  void emit(SyncStatus status) {
    currentStatus = status;
    _controller.add(status);
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  test('syncStatusProvider empieza con el estado actual y reenvía cambios',
      () async {
    final sync = _FakeSync(const SyncStatus(pending: 1));
    addTearDown(sync.dispose);
    final container = ProviderContainer(
      overrides: [syncServiceProvider.overrideWith((ref) async => sync)],
    );
    addTearDown(container.dispose);

    final statuses = <SyncStatus>[];
    container.listen(syncStatusProvider, (_, next) {
      final value = next.value;
      if (value != null) statuses.add(value);
    }, fireImmediately: true);
    await waitUntil(() => statuses.isNotEmpty);

    // El primer valor llega sin esperar a que haya un cambio: la UI no
    // arranca con el contador vacío.
    expect(statuses.first.pending, 1);

    sync.emit(const SyncStatus(pending: 0, syncing: true));
    await waitUntil(() => statuses.any((status) => status.syncing));

    expect(statuses.last.pending, 0);
  });
}
