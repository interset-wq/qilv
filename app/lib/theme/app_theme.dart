import 'package:material_ui/material_ui.dart';

class QilvColors {
  static const ink = Color(0xFF172333);
  static const jade = Color(0xFF42B8A7);
  static const amber = Color(0xFFF2B66D);
  static const paper = Color(0xFFF5F4EE);
  static const muted = Color(0xFF66727B);
  static const line = Color(0xFFD8DDD7);
}

class AppTheme {
  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: QilvColors.jade,
      brightness: Brightness.light,
      surface: QilvColors.paper,
      primary: QilvColors.ink,
      secondary: QilvColors.jade,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: QilvColors.paper,
      appBarTheme: const AppBarTheme(
        backgroundColor: QilvColors.paper,
        foregroundColor: QilvColors.ink,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      dividerColor: QilvColors.line,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: QilvColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: QilvColors.jade, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: QilvColors.ink,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
      ),
    );
  }

  static ThemeData dark() {
    const canvas = Color(0xFF101A26);
    final scheme = ColorScheme.fromSeed(
      seedColor: QilvColors.jade,
      brightness: Brightness.dark,
      surface: const Color(0xFF182534),
      primary: const Color(0xFFB5C9D0),
      secondary: QilvColors.jade,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      dividerColor: const Color(0xFF2C3946),
      cardTheme: CardThemeData(
        color: const Color(0xFF182534),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF182534),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
