import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sdcc_mobile/core/connectivity/connection_status.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 12, 17, 10, 30);

  test('escribe una línea JSON con hora, nivel, evento y campos', () {
    final lines = <String>[];
    final logger = JsonLineLogger(writer: lines.add, clock: () => fixedNow);

    logger.log(
      'sync.retry',
      level: LogLevel.warning,
      fields: {
        'type': 'CREATE_ORDER',
        'attempt': 2,
        'waitMs': const Duration(seconds: 4),
        'to': ConnectionStatus.online,
        'ok': true,
      },
    );

    expect(lines, hasLength(1));
    expect(jsonDecode(lines.single), {
      'ts': '2026-12-17T10:30:00.000Z',
      'level': 'warning',
      'event': 'sync.retry',
      'type': 'CREATE_ORDER',
      'attempt': 2,
      'waitMs': 4000,
      'to': 'online',
      'ok': true,
    });
  });

  test('omite nulos y reduce objetos complejos a su tipo', () {
    final lines = <String>[];
    final logger = JsonLineLogger(writer: lines.add, clock: () => fixedNow);

    logger.log(
      'sync.background.error',
      fields: {'missing': null, 'error': StateError('detalle privado')},
    );

    final decoded = jsonDecode(lines.single) as Map<String, dynamic>;
    expect(decoded.containsKey('missing'), isFalse);
    expect(decoded['error'], 'StateError');
    expect(lines.single, isNot(contains('detalle privado')));
  });

  test('un fallo del escritor no rompe a quien registra', () {
    final logger = JsonLineLogger(writer: (_) => throw StateError('stdout'));

    expect(() => logger.log('connectivity.changed'), returnsNormally);
  });

  test('SilentLogger no hace nada', () {
    expect(() => const SilentLogger().log('x'), returnsNormally);
  });
}
