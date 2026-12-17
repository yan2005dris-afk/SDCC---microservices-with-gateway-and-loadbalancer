import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/connectivity/connectivity_service.dart';

class _FakeNetworkSource implements DeviceNetworkSource {
  _FakeNetworkSource({required this.hasNetworkValue});

  bool hasNetworkValue;
  final _controller = StreamController<bool>.broadcast();

  @override
  Future<bool> hasNetwork() async => hasNetworkValue;

  @override
  Stream<bool> get onNetworkChanged => _controller.stream;

  void emit(bool value) {
    hasNetworkValue = value;
    _controller.add(value);
  }

  Future<void> dispose() => _controller.close();
}

void main() {
  late _FakeNetworkSource network;
  late int probeCalls;
  late bool backendUp;
  late DefaultConnectivityService service;

  setUp(() {
    network = _FakeNetworkSource(hasNetworkValue: true);
    probeCalls = 0;
    backendUp = true;
    service = DefaultConnectivityService(
      networkSource: network,
      backendProbe: () async {
        probeCalls++;
        return backendUp;
      },
    );
  });

  tearDown(() async {
    await service.dispose();
    await network.dispose();
  });

  test(
    'sin red en el dispositivo → offlineDevice y no sonda el backend',
    () async {
      network.hasNetworkValue = false;

      expect(await service.checkNow(), ConnectionStatus.offlineDevice);
      expect(service.current, ConnectionStatus.offlineDevice);
      expect(probeCalls, 0);
    },
  );

  test('con red y backend sano → online', () async {
    expect(await service.checkNow(), ConnectionStatus.online);
    expect(probeCalls, 1);
  });

  test('con red y backend caído → backendUnavailable', () async {
    backendUp = false;

    expect(await service.checkNow(), ConnectionStatus.backendUnavailable);
    expect(probeCalls, 1);
  });

  test('probe que no responde a tiempo → backendUnavailable', () async {
    final timeoutNetwork = _FakeNetworkSource(hasNetworkValue: true);
    addTearDown(timeoutNetwork.dispose);
    final slowService = DefaultConnectivityService(
      networkSource: timeoutNetwork,
      backendProbe: () => Completer<bool>().future,
      probeTimeout: const Duration(milliseconds: 20),
    );
    addTearDown(slowService.dispose);

    expect(await slowService.checkNow(), ConnectionStatus.backendUnavailable);
  });

  test('el stream emite solo cuando el estado cambia', () async {
    final events = <ConnectionStatus>[];
    final subscription = service.changes.listen(events.add);
    addTearDown(subscription.cancel);

    await service.checkNow(); // backendUnavailable inicial → online
    await service.checkNow(); // sigue online: no debe emitir
    network.emit(false); // pierde la red → offlineDevice
    await Future<void>.delayed(Duration.zero);

    expect(events, [ConnectionStatus.online, ConnectionStatus.offlineDevice]);
    expect(service.current, ConnectionStatus.offlineDevice);
  });

  test('al recuperar la red vuelve a comprobar el backend', () async {
    network.emit(false);
    await Future<void>.delayed(Duration.zero);
    expect(service.current, ConnectionStatus.offlineDevice);

    network.emit(true);
    await Future<void>.delayed(Duration.zero);
    // El listener ya lanzó la comprobación; checkNow se une a ella.
    expect(await service.checkNow(), ConnectionStatus.online);
    expect(service.current, ConnectionStatus.online);
  });

  group('reintentos y señal pasiva', () {
    late DefaultConnectivityService retrying;

    setUp(() {
      retrying = DefaultConnectivityService(
        networkSource: network,
        backendProbe: () async {
          probeCalls++;
          return backendUp;
        },
        retryDelay: (_) => const Duration(milliseconds: 10),
      );
    });

    tearDown(() => retrying.dispose());

    test('primer probe fallido al reconectar → se recupera solo', () async {
      backendUp = false;
      expect(await retrying.checkNow(), ConnectionStatus.backendUnavailable);

      // El backend ya responde, pero la red no vuelve a cambiar: solo el
      // reintento programado puede corregir el estado.
      backendUp = true;
      final online = retrying.changes.firstWhere(
        (status) => status == ConnectionStatus.online,
      );
      await online.timeout(const Duration(seconds: 2));

      expect(retrying.current, ConnectionStatus.online);
      expect(probeCalls, greaterThanOrEqualTo(2));
    });

    test('online → no programa más probes', () async {
      expect(await retrying.checkNow(), ConnectionStatus.online);
      final calls = probeCalls;

      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(probeCalls, calls);
    });

    test('una respuesta HTTP del backend marca online sin probe', () async {
      backendUp = false;
      await retrying.checkNow();
      final calls = probeCalls;

      retrying.reportReachable();

      expect(retrying.current, ConnectionStatus.online);
      expect(probeCalls, calls);
    });

    test('un fallo HTTP estando online se confirma con un probe', () async {
      await retrying.checkNow();
      backendUp = false;

      retrying.reportUnreachable();
      await retrying.changes.firstWhere(
        (status) => status == ConnectionStatus.backendUnavailable,
      );

      expect(retrying.current, ConnectionStatus.backendUnavailable);
    });
  });
}
