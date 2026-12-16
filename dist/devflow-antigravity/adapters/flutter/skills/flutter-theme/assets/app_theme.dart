import 'package:material_ui/material_ui.dart';

final class AppTheme {
  const AppTheme._();

  static ThemeData light(ColorScheme scheme) => _base(scheme);

  static ThemeData dark(ColorScheme scheme) => _base(scheme);

  static ThemeData _base(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppLayout.inputBorderRadius),
        ),
      ),
    );
  }
}
