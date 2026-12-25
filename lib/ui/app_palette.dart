import 'package:flutter/painting.dart';

/// Semantic color tokens for light/dark themes and color-blind-friendly mode.
class AppPalette {
  const AppPalette(this.dark, {this.colorFriendly = false});

  // --- Static Constants ---

  static const _darkFolderColors = [Color(0xff000000)];

  static const _lightFolderColors = [
    Color(0xffe4ecff),
    Color(0xffe0f3ef),
    Color(0xffeee7ff),
    Color(0xffffecdf),
  ];

  static const _colorFriendlyLightFolderColors = [
    Color(0xffe1efff),
    Color(0xffffe8d8),
    Color(0xffdcf3eb),
    Color(0xfff0e7ff),
  ];

  static const _darkFolderAccents = [
    Color(0xffb8c3ff),
    Color(0xff83d8cc),
    Color(0xffd8bfff),
    Color(0xffffc99f),
  ];

  static const _lightFolderAccents = [
    Color(0xff4058c8),
    Color(0xff006e66),
    Color(0xff704bb7),
    Color(0xff995523),
  ];

  static const _colorFriendlyDarkAccents = [
    Color(0xff70baff),
    Color(0xffffae78),
    Color(0xff70d2ae),
    Color(0xffd2a8ff),
  ];

  static const _colorFriendlyLightFolderAccents = [
    Color(0xff005b96),
    Color(0xffa33e00),
    Color(0xff007a5e),
    Color(0xff6842a6),
  ];

  static const _darkMatchPairs = [
    Color(0xffb8c3ff),
    Color(0xffffc99f),
    Color(0xff83d8cc),
    Color(0xffd8bfff),
  ];

  static const _lightMatchPairs = [
    Color(0xff4058c8),
    Color(0xff995523),
    Color(0xff006e66),
    Color(0xff704bb7),
  ];

  static const _colorFriendlyLightMatchPairs = [
    Color(0xff0072b2),
    Color(0xffd55e00),
    Color(0xff009e73),
    Color(0xff8e5ea2),
  ];

  // --- Fields ---

  final bool dark;
  final bool colorFriendly;

  // --- Surface & Text Getters ---

  Color get background => Color(dark ? 0xff000000 : 0xfff6f8fc);
  Color get card => Color(dark ? 0xff000000 : 0xffffffff);
  Color get border => Color(dark ? 0xff3a3a40 : 0xffdce3ee);
  Color get text => Color(dark ? 0xfff4f4f5 : 0xff17263f);

  // --- Indexed Palette Helpers ---

  /// Returns a background tint for a subject folder card at [index].
  Color folder(int index) {
    final colors = dark
        ? _darkFolderColors
        : colorFriendly
        ? _colorFriendlyLightFolderColors
        : _lightFolderColors;
    return colors[index % colors.length];
  }

  /// Returns an icon/border accent color for a subject folder at [index].
  Color folderAccent(int index) {
    final colors = colorFriendly
        ? (dark ? _colorFriendlyDarkAccents : _colorFriendlyLightFolderAccents)
        : (dark ? _darkFolderAccents : _lightFolderAccents);
    return colors[index % colors.length];
  }

  /// Returns a distinct highlight color for matching-exercise pairs at [index].
  Color matchPair(int index) {
    final colors = colorFriendly
        ? (dark ? _colorFriendlyDarkAccents : _colorFriendlyLightMatchPairs)
        : (dark ? _darkMatchPairs : _lightMatchPairs);
    return colors[index % colors.length];
  }
}
