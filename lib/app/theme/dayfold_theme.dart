import 'package:material_ui/material_ui.dart';

abstract final class DayfoldColors {
  static const Color forest = Color(0xFF263D36);
  static const Color paper = Color(0xFFF5EBDD);
  static const Color charcoal = Color(0xFF34413C);
  static const Color sage = Color(0xFFA8B7A0);
}

abstract final class DayfoldTheme {
  static ThemeData get light => _buildTheme(Brightness.light);

  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: DayfoldColors.forest,
      brightness: brightness,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: brightness == Brightness.light
          ? DayfoldColors.paper
          : const Color(0xFF171D1A),
      appBarTheme: AppBarTheme(
        backgroundColor: brightness == Brightness.light
            ? DayfoldColors.paper
            : const Color(0xFF171D1A),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}
