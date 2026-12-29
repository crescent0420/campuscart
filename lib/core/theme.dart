import 'package:material_ui/material_ui.dart';

/// The look: black on white (white on black in the dark), so the photos bring
/// all the colour.
ThemeData appTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final ink = light ? Colors.black : Colors.white;
  final paper = light ? Colors.white : Colors.black;
  final soft = light ? const Color(0xFFF3F3F3) : const Color(0xFF1C1C1C);
  final colors =
      ColorScheme.fromSeed(
        seedColor: Colors.black,
        brightness: brightness,
        dynamicSchemeVariant: DynamicSchemeVariant.monochrome,
      ).copyWith(
        primary: ink,
        onPrimary: paper,
        primaryContainer: soft,
        onPrimaryContainer: ink,
        secondaryContainer: soft,
        onSecondaryContainer: ink,
        surface: paper,
        onSurface: ink,
        onSurfaceVariant: light ? const Color(0xFF5C5C5C) : const Color(0xFFB8B8B8),
        surfaceContainerLowest: paper,
        surfaceContainerLow: light ? Colors.white : const Color(0xFF161616),
        surfaceContainer: soft,
        surfaceContainerHigh: light ? Colors.white : const Color(0xFF1C1C1C),
        surfaceContainerHighest: light ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B),
        outline: light ? const Color(0xFF767676) : const Color(0xFF8F8F8F),
        outlineVariant: light ? const Color(0xFFDDDDDD) : const Color(0xFF333333),
        surfaceTint: Colors.transparent,
      );
  final base = ThemeData(colorScheme: colors, fontFamily: 'HankenGrotesk', useMaterial3: true);
  final text = base.textTheme;
  TextStyle? title(TextStyle? style, double spacing) =>
      style?.copyWith(fontWeight: FontWeight.w500, letterSpacing: spacing, height: 1.08);
  const pill = StadiumBorder();
  OutlineInputBorder field(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color, width: width),
  );

  return base.copyWith(
    scaffoldBackgroundColor: paper,
    textTheme: text.copyWith(
      displayMedium: title(text.displayMedium, -1.8),
      displaySmall: title(text.displaySmall, -1.4),
      headlineLarge: title(text.headlineLarge, -1.2),
      headlineMedium: title(text.headlineMedium, -1),
      headlineSmall: title(text.headlineSmall, -0.8),
      titleLarge: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.4),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
      bodyLarge: text.bodyLarge?.copyWith(height: 1.5, letterSpacing: 0),
      bodyMedium: text.bodyMedium?.copyWith(height: 1.45, letterSpacing: 0),
      labelLarge: text.labelLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: paper,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size(64, 48), shape: pill),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: pill,
        side: BorderSide(color: ink, width: 1.5),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: pill),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: pill,
        backgroundColor: paper,
        selectedBackgroundColor: ink,
        selectedForegroundColor: paper,
        side: BorderSide(color: colors.outline),
        // Locked after an offer, but the choice must stay readable.
        disabledBackgroundColor: colors.surfaceContainerHighest,
        disabledForegroundColor: colors.onSurfaceVariant,
      ),
    ),
    chipTheme: ChipThemeData(
      shape: pill,
      backgroundColor: paper,
      selectedColor: ink,
      checkmarkColor: paper,
      side: BorderSide(color: colors.outlineVariant),
      labelStyle: text.labelLarge?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        letterSpacing: 0,
        color: WidgetStateColor.resolveWith((states) => states.contains(WidgetState.selected) ? paper : ink),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: paper,
      border: field(colors.outline),
      enabledBorder: field(colors.outline),
      focusedBorder: field(ink, 2),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: paper,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? ink : colors.onSurfaceVariant),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final isOn = states.contains(WidgetState.selected);
        return text.labelMedium?.copyWith(
          fontSize: 12,
          color: isOn ? ink : colors.onSurfaceVariant,
          fontWeight: isOn ? FontWeight.w700 : FontWeight.w500,
        );
      }),
    ),
  );
}
