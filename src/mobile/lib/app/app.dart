import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_router.dart';
import 'package:sdcc_mobile/app/app_theme.dart';
import 'package:sdcc_mobile/app/providers.dart';
import 'package:sdcc_mobile/data/local/database_changes.dart';
import 'package:sdcc_mobile/data/local/order_dao.dart';
import 'package:sdcc_mobile/data/local/pending_operation_dao.dart';
import 'package:sdcc_mobile/data/sync/sync_providers.dart';

class MobileApp extends ConsumerStatefulWidget {
  const MobileApp({super.key});

  @override
  ConsumerState<MobileApp> createState() => _MobileAppState();
}

class _MobileAppState extends ConsumerState<MobileApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Al volver a primer plano la red pudo cambiar sin que Android avisara
    // (p. ej. el backend se recuperó): se pide el estado real.
    switch (state) {
      case AppLifecycleState.resumed:
        // La tarea de fondo escribe en la base desde otro aislado y sus
        // avisos no llegan aquí: se releen la cola y los pedidos.
        DatabaseChanges.shared.notify({
          PendingOperationDao.table,
          OrderDao.ordersTable,
        });
        unawaited(ref.read(connectivityProvider).checkNow());
      case AppLifecycleState.paused:
        // Con pedidos por enviar, WorkManager los envía aunque se cierre la
        // app, en cuanto haya red.
        final status = ref.read(syncStatusProvider).value;
        if (status != null && status.pending > status.failed) {
          unawaited(ref.read(backgroundSyncSchedulerProvider).scheduleSoon());
        }
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SDCC Mobile',
      theme: AppTheme.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
