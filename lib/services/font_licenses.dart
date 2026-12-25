import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _bundledFontFamilies = [
  'Inter',
  'Roboto',
  'OpenSans',
  'Lexend',
  'LibreBaskerville',
];

/// Registers OFL license files for all bundled font families with Flutter's
/// [LicenseRegistry].
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final family in _bundledFontFamilies) {
      final text = await rootBundle.loadString('assets/fonts/$family/OFL.txt');
      yield LicenseEntryWithLineBreaks(['AskAgain fonts / $family'], text);
    }
  });
}
