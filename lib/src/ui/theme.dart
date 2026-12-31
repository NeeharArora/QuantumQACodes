import 'package:material_ui/material_ui.dart';

/// Clear white and cool gray, so that the codes and the verdicts bring the
/// color.
const accent = Color(0xFF2743D9);
const onVerdict = Color(0xFFFFFFFF);

/// White text is easy to read on each of these.
const goodColor = Color(0xFF0B7345);
const careColor = Color(0xFF8A4B00);
const badColor = Color(0xFFB3261E);
const plainColor = Color(0xFF475467);

ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final ink = light ? const Color(0xFF0F1728) : const Color(0xFFF4F6FB);
  final page = light ? const Color(0xFFFFFFFF) : const Color(0xFF0B0E15);
  final tile = light ? const Color(0xFFF1F4FA) : const Color(0xFF191E2A);
  final quiet = light ? const Color(0xFF526077) : const Color(0xFFA9B4C8);
  final line = light ? const Color(0xFFDDE3EE) : const Color(0xFF313A4C);
  final button = light ? accent : const Color(0xFF9DB0FF);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        primary: button,
        onPrimary: light ? const Color(0xFFFFFFFF) : const Color(0xFF0B1240),
        surface: page,
        onSurface: ink,
        onSurfaceVariant: quiet,
        surfaceContainerLow: tile,
        surfaceContainer: page,
        surfaceContainerHigh: tile,
        surfaceContainerHighest: light
            ? const Color(0xFFE1E7F3)
            : const Color(0xFF293144),
        secondaryContainer: light
            ? const Color(0xFFDFE5FF)
            : const Color(0xFF2A3766),
        onSecondaryContainer: ink,
        error: light ? badColor : const Color(0xFFFFB4AB),
        outline: quiet,
        outlineVariant: line,
      );
  final base = ThemeData(colorScheme: scheme);
  final text = base.textTheme;
  TextStyle? bold(TextStyle? s, double size, double spacing) => s?.copyWith(
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: spacing,
    height: 1.12,
    color: ink,
  );
  OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: BorderSide(color: color, width: width),
  );
  return base.copyWith(
    scaffoldBackgroundColor: page,
    dividerTheme: DividerThemeData(color: line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: page,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: page,
      elevation: 0,
      height: 68,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: page,
      titleTextStyle: bold(text.titleLarge, 21, -.3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      backgroundColor: const Color(0xFF1B2333),
      contentTextStyle: text.bodyMedium?.copyWith(
        fontSize: 15,
        color: const Color(0xFFFFFFFF),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: light
            ? BorderSide.none
            : const BorderSide(color: Color(0xFF4A556B)),
      ),
      insetPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: tile,
      errorStyle: TextStyle(fontSize: 15, color: scheme.error),
      errorMaxLines: 6,
      helperMaxLines: 6,
      hintMaxLines: 6,
      contentPadding: const EdgeInsets.all(18),
      enabledBorder: border(tile, 1),
      focusedBorder: border(button, 2),
      errorBorder: border(scheme.error, 1.5),
      focusedErrorBorder: border(scheme.error, 2),
    ),
    textTheme: text.copyWith(
      headlineMedium: bold(text.headlineMedium, 34, -.8),
      titleLarge: bold(text.titleLarge, 21, -.3),
      titleMedium: text.titleMedium?.copyWith(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -.2,
      ),
      bodyLarge: text.bodyLarge?.copyWith(
        fontSize: 17,
        height: 1.4,
        letterSpacing: -.2,
      ),
      bodyMedium: text.bodyMedium?.copyWith(
        fontSize: 15,
        height: 1.4,
        letterSpacing: -.1,
        color: quiet,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 54),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        // Round ends for one line, and still good for three.
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        textStyle: text.labelLarge?.copyWith(
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(64, 48),
        textStyle: text.labelLarge?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}
