import 'package:material_ui/material_ui.dart';

/// The look: an indigo header, white cards, and amber for the one button that
/// matters most, "Make an offer".
abstract final class Shades {
  static const indigo = Color(0xFF26237A);
  static const amber = Color(0xFFFFB62E);
  static const ink = Color(0xFF17183B);
  static const leaf = Color(0xFF17734A);

  static Color header(BuildContext context) => _isDark(context) ? const Color(0xFF1B1959) : indigo;
  static Color headerTile(BuildContext context) => _isDark(context) ? const Color(0xFF312E86) : const Color(0xFF3A37A0);
  static const onHeaderQuiet = Color(0xFFD9D9F5);

  static bool _isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
}

ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final colors = ColorScheme.fromSeed(seedColor: Shades.indigo, brightness: brightness).copyWith(
    primary: light ? Shades.indigo : const Color(0xFFC6C4FF),
    onPrimary: light ? Colors.white : const Color(0xFF1B1959),
    primaryContainer: light ? const Color(0xFFE6E6F7) : const Color(0xFF312E86),
    onPrimaryContainer: light ? Shades.indigo : const Color(0xFFE6E6F7),
    secondaryContainer: light ? const Color(0xFFE6E6F7) : const Color(0xFF312E86),
    onSecondaryContainer: light ? Shades.indigo : const Color(0xFFE6E6F7),
    surface: light ? const Color(0xFFF4F5FB) : const Color(0xFF10112A),
    onSurface: light ? Shades.ink : const Color(0xFFECECFA),
    onSurfaceVariant: light ? const Color(0xFF5B5F7A) : const Color(0xFFB4B6D3),
    surfaceContainerLowest: light ? Colors.white : const Color(0xFF1A1B3A),
    surfaceContainerLow: light ? Colors.white : const Color(0xFF1A1B3A),
    surfaceContainer: light ? Colors.white : const Color(0xFF1F2044),
    surfaceContainerHigh: light ? Colors.white : const Color(0xFF25264E),
    surfaceContainerHighest: light ? const Color(0xFFE4E6F1) : const Color(0xFF2D2F5A),
    outline: light ? const Color(0xFF757996) : const Color(0xFF8F92B5),
    outlineVariant: light ? const Color(0xFFDFE1EF) : const Color(0xFF32345F),
    error: light ? const Color(0xFFB3261E) : const Color(0xFFFFB4AB),
    onError: light ? Colors.white : const Color(0xFF690005),
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(colorScheme: colors, fontFamily: 'Figtree', useMaterial3: true);
  final text = base.textTheme;
  final corners = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  OutlineInputBorder field(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );

  return base.copyWith(
    scaffoldBackgroundColor: colors.surface,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.4, height: 1.15),
      headlineSmall: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.3, height: 1.2),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
      bodyLarge: text.bodyLarge?.copyWith(height: 1.5, letterSpacing: 0),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45, letterSpacing: 0),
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
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: corners,
        backgroundColor: colors.surfaceContainerLowest,
        selectedBackgroundColor: colors.primary,
        selectedForegroundColor: colors.onPrimary,
        side: BorderSide(color: colors.outline),
        // Locked after an offer, but the choice must stay readable.
        disabledBackgroundColor: colors.surfaceContainerHighest,
        disabledForegroundColor: colors.onSurfaceVariant,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: colors.surfaceContainerLowest,
      border: field(colors.outline),
      enabledBorder: field(colors.outline),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(backgroundColor: colors.surfaceContainerLowest),
  );
}
