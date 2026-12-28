import 'package:material_ui/material_ui.dart';

/// The look: a classroom blackboard with yellow price tags. Yellow is kept
/// for prices (and for the main button at night), so prices stand out.
abstract final class Shades {
  static const board = Color(0xFF17453B);
  static const boardNight = Color(0xFF0F1C18);
  static const chalk = Color(0xFFF7D154);
  static const ink = Color(0xFF14211C);
}

ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors = ColorScheme.fromSeed(seedColor: Shades.board, brightness: brightness).copyWith(
    primary: light ? Shades.board : Shades.chalk,
    onPrimary: light ? Colors.white : Shades.ink,
    primaryContainer: light ? const Color(0xFFD7E8DF) : const Color(0xFF24473D),
    onPrimaryContainer: light ? Shades.board : const Color(0xFFE3F0E8),
    secondaryContainer: light ? const Color(0xFFD7E8DF) : const Color(0xFF24473D),
    onSecondaryContainer: light ? Shades.board : const Color(0xFFE3F0E8),
    surface: light ? const Color(0xFFF1F5F2) : Shades.boardNight,
    onSurface: light ? Shades.ink : const Color(0xFFEAF2EC),
    onSurfaceVariant: light ? const Color(0xFF4C5B54) : const Color(0xFFB4C4BB),
    surfaceContainerLowest: light ? Colors.white : const Color(0xFF162822),
    surfaceContainerLow: light ? Colors.white : const Color(0xFF162822),
    surfaceContainer: light ? Colors.white : const Color(0xFF1A2F28),
    surfaceContainerHigh: light ? Colors.white : const Color(0xFF1F372F),
    surfaceContainerHighest: light ? const Color(0xFFE2EAE5) : const Color(0xFF27433A),
    outline: light ? const Color(0xFF6B7A73) : const Color(0xFF8CA096),
    outlineVariant: light ? const Color(0xFFD0DAD4) : const Color(0xFF2F4A41),
    error: light ? const Color(0xFFB3261E) : const Color(0xFFFFB4AB),
    onError: light ? Colors.white : const Color(0xFF690005),
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(colorScheme: colors, fontFamily: 'Schibsted Grotesk', useMaterial3: true);
  final text = base.textTheme;
  final corners = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));

  return base.copyWith(
    scaffoldBackgroundColor: colors.surface,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1.1),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.15),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      bodyLarge: text.bodyLarge?.copyWith(height: 1.5),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48), shape: corners),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: corners,
        side: BorderSide(color: colors.outline),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: corners),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: colors.outline),
      ),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: colors.surfaceContainerLowest),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: colors.surfaceContainerLowest),
  );
}
