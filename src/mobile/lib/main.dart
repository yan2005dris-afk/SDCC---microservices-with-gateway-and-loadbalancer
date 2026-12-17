import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sdcc_mobile/app/app.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/core/logging/app_logger.dart';
import 'package:sdcc_mobile/data/sync/workmanager_sync.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Sincronización con la app cerrada (D13). Si WorkManager falla la app
  // arranca igual: solo se pierde el envío en segundo plano.
  final scheduler = WorkmanagerSyncScheduler(logger: JsonLineLogger());
  await scheduler.initialize();
  unawaited(scheduler.schedulePeriodic());
  runApp(
    ProviderScope(
      overrides: [backgroundSyncSchedulerProvider.overrideWithValue(scheduler)],
      child: const MobileApp(),
    ),
  );
}
