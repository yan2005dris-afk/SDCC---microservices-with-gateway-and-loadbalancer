import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Nivel de un evento de log.
enum LogLevel { info, warning, error }

/// Escritor de una línea de log (por defecto `debugPrint`).
typedef LogLineWriter = void Function(String line);

/// Log estructurado de eventos de la app.
///
/// Cada evento lleva un nombre estable (`sync.sent`, `connectivity.changed`…)
/// y campos simples. **Nunca** se registran tokens, correos, nombres ni
/// payloads: quien llama pasa solo tipos, contadores, estados y códigos HTTP.
abstract interface class AppLogger {
  void log(
    String event, {
    LogLevel level = LogLevel.info,
    Map<String, Object?> fields = const {},
  });
}

/// Escribe una línea JSON por evento en stdout (logcat en Android):
/// `{"ts":"…","level":"info","event":"sync.sent","type":"CREATE_ORDER"}`.
///
/// Mismo formato que el logging básico estructurado del backend, así se puede
/// filtrar con las mismas herramientas (`adb logcat | grep '"event"'`).
class JsonLineLogger implements AppLogger {
  JsonLineLogger({LogLineWriter? writer, DateTime Function()? clock})
    : _writer = writer ?? debugPrint,
      _clock = clock ?? DateTime.now;

  final LogLineWriter _writer;
  final DateTime Function() _clock;

  @override
  void log(
    String event, {
    LogLevel level = LogLevel.info,
    Map<String, Object?> fields = const {},
  }) {
    final line = <String, Object?>{
      'ts': _clock().toUtc().toIso8601String(),
      'level': level.name,
      'event': event,
      for (final entry in fields.entries)
        if (entry.value != null) entry.key: _plain(entry.value),
    };
    try {
      _writer(jsonEncode(line));
    } on Object {
      // El log nunca debe romper el flujo que lo emite.
    }
  }

  /// Solo valores JSON simples; el resto se reduce a su tipo, sin contenido.
  static Object? _plain(Object? value) => switch (value) {
    final num number => number,
    final bool flag => flag,
    final String text => text,
    final Enum item => item.name,
    final Duration duration => duration.inMilliseconds,
    _ => value.runtimeType.toString(),
  };
}

/// Logger que no escribe nada (valor por defecto en tests y servicios).
class SilentLogger implements AppLogger {
  const SilentLogger();

  @override
  void log(
    String event, {
    LogLevel level = LogLevel.info,
    Map<String, Object?> fields = const {},
  }) {}
}
