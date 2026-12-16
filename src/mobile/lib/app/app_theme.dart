import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF315DA8)),
    useMaterial3: true,
  );
}
