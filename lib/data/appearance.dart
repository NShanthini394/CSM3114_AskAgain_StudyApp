/// User-configurable study typography options (font family and text scale).
library;

/// Bundled font families available in profile appearance settings.
const studyFontFamilies = [
  'Inter',
  'Roboto',
  'Open Sans',
  'Lexend',
  'Libre Baskerville',
];

/// Named text size presets mapped to their text scaling multipliers.
const studyTextSizes = {
  'Small': .9,
  'Standard': 1.0,
  'Large': 1.15,
  'Extra large': 1.3,
};

/// Returns [value] if it is a supported font family, otherwise the default.
String savedFontFamily(String? value) =>
    studyFontFamilies.contains(value) ? value! : studyFontFamilies.first;

/// Returns [value] if it is a supported text size label, otherwise `'Standard'`.
String savedTextSize(String? value) =>
    studyTextSizes.containsKey(value) ? value! : 'Standard';

/// Resolves the numeric text scale factor for a saved text [size] label.
double studyTextScale(String? size) => studyTextSizes[savedTextSize(size)]!;
