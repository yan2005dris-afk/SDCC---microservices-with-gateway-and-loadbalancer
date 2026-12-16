import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_router.dart';
import 'package:sdcc_mobile/app/app_theme.dart';

class MobileApp extends ConsumerWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'SDCC Mobile',
      theme: AppTheme.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
