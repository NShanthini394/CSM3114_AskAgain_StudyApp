// Standalone checks for device time zone resolution, DST handling, and
// unknown/missing identifier fallbacks.

import 'dart:io';

import 'package:askagain/services/device_time_zone.dart';
import 'package:timezone/data/latest.dart' as reduced;
import 'package:timezone/timezone.dart' as tz;

void main() {
  void check(bool passed, String label) {
    if (!passed) throw StateError(label);
    stdout.writeln('PASS $label');
  }

  // --- Reduced Database Regression ---
  reduced.initializeTimeZones();
  var reproducedCrash = false;
  try {
    tz.getLocation('Asia/Kuala_Lumpur');
  } on tz.LocationNotFoundException {
    reproducedCrash = true;
  }
  check(
    reproducedCrash,
    'Reproduced the reported crash with the previous reduced database',
  );

  // --- Known IANA Time Zones ---
  final malaysiaZone = configureDeviceTimeZone(
    'Asia/Kuala_Lumpur',
    const Duration(hours: 8),
  );
  final reminderTime = tz.TZDateTime(malaysiaZone, 2026, 11, 19, 18);
  check(
    reminderTime.timeZoneOffset == const Duration(hours: 8),
    'Kuala Lumpur resolves to UTC+8',
  );
  check(
    reminderTime.isAtSameMomentAs(DateTime.utc(2026, 11, 19, 10)),
    '6 pm reminder preserves Malaysian wall-clock time',
  );

  final londonZone = configureDeviceTimeZone('Europe/London', Duration.zero);
  check(
    tz.TZDateTime(londonZone, 2026, 7, 1).timeZoneOffset ==
            const Duration(hours: 1) &&
        tz.TZDateTime(londonZone, 2026, 12, 1).timeZoneOffset == Duration.zero,
    'Known zones preserve seasonal clock changes',
  );

  // --- Fallback & Negative Offsets ---
  final fallbackZone = configureDeviceTimeZone(
    'Vendor/Unknown',
    const Duration(hours: 5, minutes: 30),
  );
  check(
    tz.TZDateTime(
      fallbackZone,
      2026,
      11,
      19,
      18,
    ).isAtSameMomentAs(DateTime.utc(2026, 11, 19, 12, 30)),
    'Unknown device name uses the phone offset without blocking startup',
  );

  final negativeOffsetZone = configureDeviceTimeZone(
    '',
    const Duration(hours: -4),
  );
  check(
    tz.TZDateTime(negativeOffsetZone, 2026, 11, 19).timeZoneOffset ==
        const Duration(hours: -4),
    'Missing identifier supports negative device offsets',
  );
}
