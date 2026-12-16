import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/features/orders/application/orders_dependencies.dart';

import 'support/orders_fakes.dart';

void main() {
  test('connectionStatusProvider comprueba al abrir y reenvía cambios',
      () async {
    final connectivity = FakeConnectivityService(
      status: ConnectionStatus.offlineDevice,
    );
    addTearDown(connectivity.dispose);
    final container = ProviderContainer(
      overrides: [
        ordersDependenciesProvider.overrideWith(
          (ref) async => fakeOrdersDependencies(connectivity: connectivity),
        ),
      ],
    );
    addTearDown(container.dispose);

    final statuses = <ConnectionStatus>[];
    container.listen(connectionStatusProvider, (_, next) {
      final value = next.value;
      if (value != null) statuses.add(value);
    }, fireImmediately: true);
    await waitUntil(() => statuses.isNotEmpty);

    // El primer valor es una comprobación fresca, no el estado inicial ciego.
    expect(statuses.first, ConnectionStatus.offlineDevice);
    expect(connectivity.checkNowCalls, 1);

    connectivity.emit(ConnectionStatus.online);
    await waitUntil(() => statuses.last == ConnectionStatus.online);
  });

  test('noAutomaticRetry desactiva los reintentos del provider', () {
    expect(noAutomaticRetry(3, StateError('backend caído')), isNull);
  });
}

/// Espera hasta que [condition] se cumpla; falla el test si no ocurre.
Future<void> waitUntil(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await pumpEventQueue(times: 1);
  }
  expect(condition(), isTrue, reason: 'La condición no se cumplió a tiempo');
}
