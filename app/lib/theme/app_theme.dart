import 'package:material_ui/material_ui.dart';

/// Design tokens mirrored from docs/ui-design.html.
class QilvColors {
  static const ink = Color(0xFF172333);
  static const inkSoft = Color(0xFF536271);
  static const muted = Color(0xFF82909B);
  static const line = Color(0xFFE8EDEB);
  static const canvas = Color(0xFFF7F9F8);
  static const paper = Color(0xFFFFFFFF);
  static const jade = Color(0xFF42A995);
  static const jadeBright = Color(0xFF42B8A7);
  static const jadeDark = Color(0xFF287C70);
  static const jadeWash = Color(0xFFEAF5F2);
  static const amber = Color(0xFFF2B66D);
  static const blueWash = Color(0xFFEDF1F7);
}

class AppTheme {
  static ThemeData light() => _build(Brightness.light);

  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final canvas = dark ? const Color(0xFF101A26) : QilvColors.canvas;
    final surface = dark ? const Color(0xFF182534) : Colors.white;
    final surfaceSoft = dark
        ? const Color(0xFF1F2F3E)
        : const Color(0xFFF4F7F5);
    final ink = dark ? const Color(0xFFE6EEF0) : QilvColors.ink;
    final inkSoft = dark ? const Color(0xFFB6C4CA) : QilvColors.inkSoft;
    final muted = dark ? const Color(0xFF95A7B0) : QilvColors.muted;
    final line = dark ? const Color(0xFF2C3946) : QilvColors.line;
    final primary = dark ? const Color(0xFF8FD3C3) : QilvColors.jadeDark;
    final jadeStrong = dark ? const Color(0xFF3A9A87) : QilvColors.jade;
    final jadeWash = dark ? const Color(0xFF1D3835) : QilvColors.jadeWash;
    final onJadeWash = dark ? const Color(0xFFB9E5DA) : QilvColors.jadeDark;
    final secondaryContainer = dark
        ? const Color(0xFF203B38)
        : const Color(0xFFEAF3F0);
    final tertiaryContainer = dark
        ? const Color(0xFF3C3122)
        : const Color(0xFFFBF1E4);
    final tertiaryInk = dark
        ? const Color(0xFFF0D4AE)
        : const Color(0xFF6B4E2E);
    final errorContainer = dark
        ? const Color(0xFF4A2628)
        : const Color(0xFFFCE9E8);
    final outline = dark ? const Color(0xFF3A4A57) : const Color(0xFFC9D5D1);

    final scheme =
        ColorScheme.fromSeed(
          seedColor: QilvColors.jade,
          brightness: brightness,
        ).copyWith(
          primary: primary,
          onPrimary: dark ? const Color(0xFF0D211E) : Colors.white,
          primaryContainer: jadeWash,
          onPrimaryContainer: onJadeWash,
          secondary: jadeStrong,
          onSecondary: Colors.white,
          secondaryContainer: secondaryContainer,
          onSecondaryContainer: onJadeWash,
          tertiary: QilvColors.amber,
          onTertiary: const Color(0xFF4C3A22),
          tertiaryContainer: tertiaryContainer,
          onTertiaryContainer: tertiaryInk,
          errorContainer: errorContainer,
          onErrorContainer: dark
              ? const Color(0xFFF6C9C7)
              : const Color(0xFF6B2B2A),
          surface: surface,
          onSurface: ink,
          onSurfaceVariant: muted,
          surfaceContainerLowest: canvas,
          surfaceContainerLow: dark ? const Color(0xFF16232F) : Colors.white,
          surfaceContainer: dark ? const Color(0xFF1B2A38) : Colors.white,
          surfaceContainerHigh: surfaceSoft,
          surfaceContainerHighest: surfaceSoft,
          outline: outline,
          outlineVariant: line,
        );

    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      canvasColor: canvas,
      dividerColor: line,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: dark
            ? Colors.transparent
            : const Color(0xFF172333).withValues(alpha: .08),
        elevation: dark ? 0 : 1.2,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      dividerTheme: DividerThemeData(color: line, thickness: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: .18),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF15222F) : const Color(0xFFFCFDFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        hintStyle: TextStyle(color: muted, fontSize: 13),
        labelStyle: TextStyle(color: inkSoft, fontSize: 13),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: jadeStrong, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: jadeStrong,
          foregroundColor: Colors.white,
          disabledBackgroundColor: line,
          disabledForegroundColor: muted,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: inkSoft,
          backgroundColor: surface,
          disabledForegroundColor: muted,
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          side: BorderSide(color: line),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(11),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: jadeWash,
        disabledColor: surfaceSoft,
        side: BorderSide(color: line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        showCheckmark: false,
        labelStyle: TextStyle(
          fontSize: 12,
          color: inkSoft,
          fontWeight: FontWeight.w500,
        ),
        secondaryLabelStyle: TextStyle(
          fontSize: 12,
          color: onJadeWash,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 64,
        indicatorColor: jadeWash,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(size: 22, color: selected ? primary : muted);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? primary : muted,
          );
        }),
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 3,
        activeTrackColor: jadeStrong,
        inactiveTrackColor: line,
        disabledActiveTrackColor: muted,
        disabledInactiveTrackColor: line,
        thumbColor: jadeStrong,
        overlayColor: QilvColors.jade.withValues(alpha: .14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surface,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
          side: BorderSide(color: line),
        ),
        contentTextStyle: TextStyle(color: ink, fontSize: 13),
        actionTextColor: primary,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: jadeStrong,
        linearTrackColor: line,
        circularTrackColor: line,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 500),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF263948) : QilvColors.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );

    return base.copyWith(
      textTheme: base.textTheme.copyWith(
        headlineSmall: base.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
          color: ink,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
          color: ink,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        titleSmall: base.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(
          color: ink,
          height: 1.5,
        ),
        bodySmall: base.textTheme.bodySmall?.copyWith(
          color: muted,
          height: 1.5,
        ),
      ),
    );
  }
}
