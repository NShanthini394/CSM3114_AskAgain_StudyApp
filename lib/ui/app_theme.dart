import 'package:material_ui/material_ui.dart';

import 'app_palette.dart';

/// Builds the Material 3 [ThemeData] for AskAgain using [brightness],
/// [fontFamily], and optional [colorFriendly] high-contrast accents.
ThemeData appTheme(
  Brightness brightness, {
  String fontFamily = 'Inter',
  bool colorFriendly = false,
}) {
  final isDark = brightness == Brightness.dark;
  final palette = AppPalette(isDark, colorFriendly: colorFriendly);
  final scheme = _buildColorScheme(
    brightness: brightness,
    palette: palette,
    isDark: isDark,
    colorFriendly: colorFriendly,
  );
  final roundedShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: palette.background,
    colorScheme: scheme,
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      foregroundColor: palette.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: _buildInputDecorationTheme(palette, scheme),
    cardTheme: CardThemeData(
      color: palette.card,
      surfaceTintColor: Colors.transparent,
      elevation: isDark ? 0 : 1,
      shadowColor: const Color(0x160d1830),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: palette.border),
      ),
      margin: const EdgeInsets.symmetric(vertical: 5),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: roundedShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: roundedShape,
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      shape: roundedShape,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.background,
      indicatorColor: scheme.primaryContainer,
      elevation: 0,
      height: 72,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

// --- Theme Helpers ---

ColorScheme _buildColorScheme({
  required Brightness brightness,
  required AppPalette palette,
  required bool isDark,
  required bool colorFriendly,
}) {
  final seedColor = colorFriendly
      ? const Color(0xff005b96)
      : const Color(0xff4f46e5);

  return ColorScheme.fromSeed(
    seedColor: seedColor,
    brightness: brightness,
  ).copyWith(
    primary: colorFriendly
        ? Color(isDark ? 0xff9ccfff : 0xff005b96)
        : Color(isDark ? 0xffc0c3ff : 0xff4f46e5),
    onPrimary: colorFriendly
        ? Color(isDark ? 0xff003353 : 0xffffffff)
        : Color(isDark ? 0xff25266d : 0xffffffff),
    primaryContainer: colorFriendly
        ? Color(isDark ? 0xff004b73 : 0xffd8e9ff)
        : Color(isDark ? 0xff3d3f8f : 0xffe7e7ff),
    onPrimaryContainer: colorFriendly
        ? Color(isDark ? 0xffd1e7ff : 0xff001b33)
        : Color(isDark ? 0xffe2e0ff : 0xff1b1b5b),
    secondary: colorFriendly
        ? Color(isDark ? 0xffffb68d : 0xffa33e00)
        : Color(isDark ? 0xffd8bfff : 0xff6d4cc3),
    onSecondary: colorFriendly
        ? Color(isDark ? 0xff512000 : 0xffffffff)
        : Color(isDark ? 0xff3e1a74 : 0xffffffff),
    secondaryContainer: colorFriendly
        ? Color(isDark ? 0xff763400 : 0xffffdcc7)
        : Color(isDark ? 0xff552f8e : 0xffeddcff),
    onSecondaryContainer: colorFriendly
        ? Color(isDark ? 0xffffdbc5 : 0xff351000)
        : Color(isDark ? 0xfff0deff : 0xff27114f),
    tertiary: colorFriendly
        ? Color(isDark ? 0xff87ddbf : 0xff007a5e)
        : Color(isDark ? 0xff83d8cc : 0xff006e66),
    onTertiary: colorFriendly
        ? Color(isDark ? 0xff00382a : 0xffffffff)
        : Color(isDark ? 0xff003833 : 0xffffffff),
    tertiaryContainer: colorFriendly
        ? Color(isDark ? 0xff00513d : 0xffa7f2d7)
        : Color(isDark ? 0xff00544c : 0xffb2f1e9),
    onTertiaryContainer: colorFriendly
        ? Color(isDark ? 0xffa3f2d3 : 0xff002117)
        : Color(isDark ? 0xffa0f2e6 : 0xff00201e),
    error: Color(isDark ? 0xffffb4ab : 0xffb3261e),
    onError: Color(isDark ? 0xff690005 : 0xffffffff),
    errorContainer: Color(isDark ? 0xff93000a : 0xfff9dedc),
    onErrorContainer: Color(isDark ? 0xffffdad6 : 0xff410e0b),
    surface: palette.background,
    onSurface: palette.text,
    surfaceDim: palette.background,
    surfaceBright: palette.card,
    surfaceContainerLowest: palette.card,
    surfaceContainerLow: palette.card,
    surfaceContainer: palette.card,
    surfaceContainerHigh: palette.card,
    surfaceContainerHighest: palette.card,
    outline: palette.border,
    outlineVariant: palette.border,
  );
}

InputDecorationTheme _buildInputDecorationTheme(
  AppPalette palette,
  ColorScheme scheme,
) {
  final borderRadius = BorderRadius.circular(16);

  return InputDecorationTheme(
    helperMaxLines: 3,
    filled: true,
    fillColor: palette.card,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: OutlineInputBorder(borderRadius: borderRadius),
    enabledBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(color: palette.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(color: scheme.primary, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(color: scheme.error),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: borderRadius,
      borderSide: BorderSide(color: scheme.error, width: 1.5),
    ),
  );
}
