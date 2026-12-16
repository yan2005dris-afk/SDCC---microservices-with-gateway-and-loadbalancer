import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sdcc_mobile/app/app_theme.dart';

class MobileApp extends StatelessWidget {
  const MobileApp({required this.router, super.key});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'SDCC Mobile',
      theme: AppTheme.light,
      routerConfig: router,
    );
  }
}
